import AppKit
import ApplicationServices

/// Coordinates drag gestures, real windows, and floating tab strips.
@MainActor
final class TabGroupController: NSObject {
    let engine: WindowEngine
    private lazy var dragMonitor: DragMonitor = {
        let m = DragMonitor()
        m.onNativeDrag = { [weak self] point in self?.nativeDragBegan(at: point) }
        return m
    }()

    let observer = AXObserverBridge()
    let appFocusObserver = AXAppObserverBridge()
    let windowCreationObserver = AXAppObserverBridge()
    let ownPID = ProcessInfo.processInfo.processIdentifier

    var config = TabbedConfig.load()
    lazy var keyboardMonitor: KeyboardShortcutMonitor = {
        let monitor = KeyboardShortcutMonitor(settings: config.shortcuts)
        monitor.delegate = self
        return monitor
    }()

    var chooseWindows: ((TabGroup?) -> Void)?
    var onFailure: ((String) -> Void)?
    var groups: [TabGroup] = []
    var autoAddNewWindowsToStack = AppSettings.autoAddNewWindowsToStack
    var alwaysUseCompactMode = AppSettings.alwaysUseCompactMode

    var panelSyncScheduled = false
    var isApplyingLayout = false
    weak var mostRecentGroup: TabGroup?

    var activeMoveTimer: Timer?
    weak var activeMoveGroup: TabGroup?
    var activeMoveDeadline: Date = .distantPast

    init(engine: WindowEngine) {
        self.engine = engine
        super.init()
        observer.onEvent = { [weak self] id, notification in
            self?.handleWindowNotification(id: id, notification: notification)
        }
        appFocusObserver.onEvent = { [weak self] _, _, _ in
            self?.syncPanelZOrderWithFrontmostGroupSoon()
        }
        windowCreationObserver.onEvent = { [weak self] pid, notification, element in
            guard notification == kAXWindowCreatedNotification else { return }
            self?.handleWindowCreated(pid: pid, element: element)
        }
    }

    func start() {
        dragMonitor.start()
        keyboardMonitor.start()
        observeSpaceChanges()
        observeApplicationChanges()
        if autoAddNewWindowsToStack {
            observeRunningAppsForWindowCreation()
        }
    }

    func saveShortcuts(_ settings: ShortcutSettings) throws {
        try TabbedConfig.saveShortcuts(settings)
        config.shortcuts = settings
        keyboardMonitor.apply(settings: settings)
    }

    func nativeDragBegan(at point: CGPoint) {
        guard let id = engine.frontmostWindowID(), let group = group(containing: id),
              group.activeWindow?.id == id, !group.isMinimized,
              let active = group.activeWindow, let frame = displayedFrame(of: active),
              frame.insetBy(dx: -8, dy: -8).contains(point),
              !frame.insetBy(dx: 8, dy: 8).contains(point) || point.y >= frame.maxY - 32 else { return }
        // A deliberate edge/title drag takes precedence over a pending size write.
        group.awaitingGroupFrame.remove(id)
        group.focusRequestUntil = .distantPast
        beginTrackingActiveMove(for: group)
    }

    // MARK: - Core action

    /// Tab `dragged` onto `target`, preserving the target frame.
    func formGroup(dragged: ManagedWindow, target: ManagedWindow, knownFrame: CGRect? = nil) {
        guard dragged.id != target.id,
              var targetFrame = knownFrame ?? engine.frame(of: target) else {
            return
        }

        // Leave space for the strip when the target touches the menu bar.
        if group(containing: target.id) == nil,
           let screen = NSScreen.screens.first(where: { $0.visibleFrame.contains(
                CGPoint(x: targetFrame.midX, y: targetFrame.midY)) }) {
            let availableTop = screen.visibleFrame.maxY - Theme.stripHeight
            let excess = targetFrame.maxY - availableTop
            if excess > 0, targetFrame.height - excess >= 160 {
                targetFrame.size.height -= excess
                engine.setFrame(targetFrame, of: target)
            }
        }
        let targetSpace = engine.spaceID(of: target)
        if let draggedSpace = engine.spaceID(of: dragged),
           let targetSpace,
           draggedSpace != targetSpace {
            engine.move(dragged, toSpaceOf: target)
        }

        if let sourceGroup = group(containing: dragged.id), !sourceGroup.contains(target.id) {
            remove(dragged.id, from: sourceGroup, keepWindowObserved: true)
        }

        engine.setFrame(targetFrame, of: dragged)

        let destination: TabGroup
        if let existing = group(containing: target.id) {
            destination = existing
            destination.contentFrame = targetFrame
            destination.spaceID = targetSpace
            if !destination.contains(dragged.id) {
                destination.windows.append(dragged)
            }
            destination.activeIndex = destination.windows.firstIndex { $0.id == dragged.id } ?? destination.activeIndex
        } else {
            destination = TabGroup(
                windows: [target, dragged],
                activeIndex: 1,
                contentFrame: targetFrame,
                spaceID: targetSpace
            )
            wire(destination)
            groups.append(destination)
        }

        observeWindows(in: destination)
        markRecentlyUsed(destination)
        updateFocusObservers()
        applyLayout(for: destination)
    }

    private func wire(_ group: TabGroup) {
        group.viewModel.onZoom = { [weak self, weak group] in
            guard let self, let group else { return }
            self.toggleZoom(group)
        }
        group.viewModel.onMinimize = { [weak self, weak group] in
            guard let group else { return }
            self?.setGroupMinimized(true, group: group)
        }
        group.viewModel.onAdd = { [weak self, weak group] in self?.chooseWindows?(group) }
        group.viewModel.onColor = { [weak group] id, color in
            guard let group, let window = group.windows.first(where: { $0.id == id }) else { return }
            window.setTabColor(color)
            group.syncViewModel()
        }
        group.viewModel.onSelect = { [weak self, weak group] id in
            guard let self, let group else { return }
            self.selectTab(id, in: group)
        }
        group.viewModel.onClose = { [weak self, weak group] id in
            guard let self, let group else { return }
            self.untab(id, from: group)
        }
        group.viewModel.onActivateActive = { [weak self, weak group] in
            guard let self, let group, let active = group.activeWindow else { return }
            self.selectTab(active.id, in: group)
        }
        group.viewModel.onMoveBegan = { [weak group] in
            group?.moveAnchorFrame = group?.contentFrame
        }
        group.viewModel.onMoveChanged = { [weak self, weak group] translation in
            guard let self, let group, let anchor = group.moveAnchorFrame else { return }
            let frame = anchor.offsetBy(dx: translation.width, dy: translation.height)
            self.followActiveFrame(frame, in: group)
            if let active = group.activeWindow {
                self.engine.setFrame(group.contentFrame, of: active)
            }
        }
        group.viewModel.onMoveEnded = { [weak self, weak group] in
            guard let self, let group else { return }
            group.moveAnchorFrame = nil
            self.applyLayout(for: group)
        }
    }

    func group(containing id: WindowID) -> TabGroup? {
        groups.first { $0.contains(id) }
    }
}
