import AppKit

extension TabGroupController {
    func add(_ window: ManagedWindow, to group: TabGroup) {
        if group.contains(window.id) {
            group.activeIndex = group.windows.firstIndex { $0.id == window.id } ?? group.activeIndex
            applyLayout(for: group)
            return
        }

        if let sourceGroup = self.group(containing: window.id), sourceGroup !== group {
            remove(window.id, from: sourceGroup, keepWindowObserved: true)
        }

        if let reference = group.activeWindow,
           let windowSpace = engine.spaceID(of: window),
           let groupSpace = group.spaceID,
           windowSpace != groupSpace {
            engine.move(window, toSpaceOf: reference)
        }

        group.windows.append(window)
        group.activeIndex = group.windows.count - 1
        observeWindows(in: group)
        markRecentlyUsed(group)
        updateFocusObservers()
        applyLayout(for: group)
    }

    func positionPanel(for group: TabGroup) {
        guard !group.isMinimized else { return }
        let compact = group.useCompact
        if group.viewModel.compact != compact {
            group.viewModel.compact = compact
        }
        group.panel.applyLayout(
            compact: compact,
            resting: group.stripFrame,
            expanded: compact ? group.compactExpandedFrame : group.stripFrameAbove
        )
    }

    func applyLayout(for group: TabGroup) {
        guard !group.isMinimized, isGroupOnActiveSpace(group) else {
            group.panel.hide()
            group.syncViewModel()
            return
        }

        isApplyingLayout = true
        for window in group.windows {
            _ = engine.refreshTitle(window)
            align(window, in: group)
        }
        if let active = group.activeWindow {
            engine.raise(active)
        }
        isApplyingLayout = false

        positionPanel(for: group)
        syncPanelZOrderWithFrontmostGroupSoon()
        group.syncViewModel()
    }

    // Keep the previous window beneath its successor so the compositor always
    // has content at the group's frame, including while another app takes focus.
    func displayedFrame(of window: ManagedWindow) -> CGRect? {
        engine.windowServerFrame(of: window.id) ?? engine.frame(of: window)
    }

    func align(_ window: ManagedWindow, in group: TabGroup) {
        if displayedFrame(of: window) != group.contentFrame {
            group.awaitingGroupFrame.insert(window.id)
            engine.setFrame(group.contentFrame, of: window)
        }
        if displayedFrame(of: window) == group.contentFrame {
            group.awaitingGroupFrame.remove(window.id)
        }
    }

    func captureActiveFrame(in group: TabGroup) {
        guard let active = group.activeWindow, let frame = displayedFrame(of: active),
              !frame.isEmpty else { return }
        if frame == group.contentFrame {
            group.awaitingGroupFrame.remove(active.id)
        } else if !group.awaitingGroupFrame.contains(active.id), Date() >= group.focusRequestUntil {
            followActiveFrame(frame, in: group)
        }
    }

    func toggleZoom(_ group: TabGroup) {
        guard !group.isMinimized, let visible = group.screen?.visibleFrame else { return }
        endTrackingActiveMove()
        captureActiveFrame(in: group)
        if let original = group.frameBeforeZoom {
            group.contentFrame = original
            group.frameBeforeZoom = nil
        } else {
            group.frameBeforeZoom = group.contentFrame
            var target = visible
            if !group.useCompact { target.size.height -= Theme.stripHeight }
            group.contentFrame = target
        }
        for window in group.windows { align(window, in: group) }
        positionPanel(for: group)
    }

    func followActiveFrame(_ frame: CGRect, in group: TabGroup) {
        guard frame != group.contentFrame else { return }
        group.frameBeforeZoom = nil
        group.contentFrame = frame
        for window in group.windows where window.id != group.activeWindow?.id {
            align(window, in: group)
        }
        positionPanel(for: group)
    }

    func selectTab(_ id: WindowID, in group: TabGroup) {
        guard !group.isMinimized, isGroupOnActiveSpace(group),
              let idx = group.windows.firstIndex(where: { $0.id == id }) else { return }
        if group.activeIndex == idx && group.panel.isVisible { return }
        // A click can beat the AX moved notification after a title-bar drag.
        if activeMoveGroup === group { endTrackingActiveMove() }
        captureActiveFrame(in: group)
        group.activeIndex = idx
        let active = group.windows[idx]
        let deadline = Date().addingTimeInterval(0.25)
        group.focusRequestUntil = deadline
        align(active, in: group)
        engine.activate(active)
        if !group.panel.isVisible { syncPanelZOrderWithFrontmostGroup() }
        if group.viewModel.activeID != id { group.viewModel.activeID = id }
        markRecentlyUsed(group)
        // Focus notifications from the previous app can arrive after the click.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self, weak group] in
            guard let self, let group, group.focusRequestUntil == deadline, !group.isMinimized,
                  group.activeWindow?.id == id, self.groups.contains(where: { $0 === group }) else { return }
            self.align(active, in: group)
            self.syncPanelZOrderWithFrontmostGroup()
        }
    }

    func untab(_ id: WindowID, from group: TabGroup) {
        guard let window = group.windows.first(where: { $0.id == id }) else { return }
        let base = group.contentFrame
        remove(id, from: group, keepWindowObserved: false)
        let offset: CGFloat = 32
        let size = engine.frame(of: window)?.size ?? base.size
        engine.setFrame(CGRect(x: base.minX + offset, y: base.minY - offset,
                               width: size.width, height: size.height), of: window)
        engine.activate(window)
    }

    func remove(_ id: WindowID, from group: TabGroup, keepWindowObserved: Bool) {
        guard let idx = group.windows.firstIndex(where: { $0.id == id }) else { return }
        group.awaitingGroupFrame.remove(id)
        group.windows.remove(at: idx)
        if !keepWindowObserved {
            observer.unobserve(id)
        }

        if group.windows.count <= 1 {
            dissolve(group)
            return
        }

        if idx < group.activeIndex {
            group.activeIndex -= 1
        } else if group.activeIndex >= group.windows.count {
            group.activeIndex = group.windows.count - 1
        }

        applyLayout(for: group)
        updateFocusObservers()
    }

    func dissolve(_ group: TabGroup) {
        group.panel.hide()
        for window in group.windows {
            observer.unobserve(window.id)
            if group.isMinimized { _ = engine.setMinimized(false, for: window) }
            engine.setFrame(group.contentFrame, of: window)
        }
        groups.removeAll { $0 === group }
        if mostRecentGroup === group {
            mostRecentGroup = groups.last
        }
        updateFocusObservers()
    }
}
