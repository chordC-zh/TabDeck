import AppKit

/// Real windows sharing one frame and one floating tab strip.
@MainActor
final class TabGroup {
    let id = UUID()
    let viewModel = TabGroupViewModel()
    let panel: TabBarPanel

    var windows: [ManagedWindow]
    var isMinimized = false
    var focusRequestUntil: Date = .distantPast
    var activeIndex: Int

    /// Shared content frame in AppKit screen coordinates.
    var contentFrame: CGRect

    var frameBeforeZoom: CGRect?
    // A window that has not accepted the requested geometry cannot supply the
    // next group size merely because it has become the selected tab.
    var awaitingGroupFrame = Set<WindowID>()

    var screen: NSScreen? {
        let candidates = NSScreen.screens.filter { $0.frame.intersects(contentFrame) }
        return candidates.max { lhs, rhs in
            let a = lhs.frame.intersection(contentFrame), b = rhs.frame.intersection(contentFrame)
            return a.width * a.height < b.width * b.height
        } ?? NSScreen.main
    }

    var spaceID: UInt64?
    var moveAnchorFrame: CGRect?

    init(windows: [ManagedWindow], activeIndex: Int, contentFrame: CGRect, spaceID: UInt64?) {
        self.windows = windows
        self.activeIndex = activeIndex
        self.contentFrame = contentFrame
        self.spaceID = spaceID
        self.panel = TabBarPanel(model: viewModel)
        syncViewModel()
    }

    var activeWindow: ManagedWindow? {
        windows.indices.contains(activeIndex) ? windows[activeIndex] : nil
    }

    func contains(_ id: WindowID) -> Bool {
        windows.contains { $0.id == id }
    }

    var hasRoomAbove: Bool {
        let ceiling = screen?.visibleFrame.maxY ?? contentFrame.maxY
        return contentFrame.maxY + Theme.stripHeight <= ceiling
    }

    var useCompact: Bool {
        AppSettings.alwaysUseCompactMode
            || ProcessInfo.processInfo.environment["TABBED_FORCE_COMPACT"] != nil
    }

    var stripFrameAbove: CGRect {
        CGRect(x: contentFrame.minX, y: contentFrame.maxY,
               width: contentFrame.width, height: Theme.stripHeight)
    }

    var compactPillFrame: CGRect {
        let height = Theme.stripHeight
        let inset = Theme.compactInset
        let count = CGFloat(max(windows.count, 1))
        let width = min(count * Theme.compactIconSlot + Theme.compactPillPadding * 2,
                        contentFrame.width - inset * 2)
        let x = contentFrame.maxX - width - inset
        let y = contentFrame.maxY - height - inset
        return CGRect(x: x, y: y, width: width, height: height)
    }

    var compactExpandedFrame: CGRect {
        let inset = Theme.compactInset
        return CGRect(x: contentFrame.minX + inset,
                      y: contentFrame.maxY - Theme.stripHeight - inset,
                      width: contentFrame.width - inset * 2,
                      height: Theme.stripHeight)
    }

    var stripFrame: CGRect {
        useCompact ? compactPillFrame : (hasRoomAbove ? stripFrameAbove : compactExpandedFrame)
    }

    func syncViewModel() {
        viewModel.tabs = windows.map(\.descriptor)
        viewModel.activeID = activeWindow?.id
    }
}
