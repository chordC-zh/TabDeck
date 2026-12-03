import AppKit

extension TabGroupController {
    // Activation can reach us before WindowServer has reordered the old app.
    // Only a window owned by the foreground process can own the strip.
    private func focusedMember() -> (TabGroup, Int)? {
        guard let pid = engine.frontmostApplicationPID,
              groups.contains(where: { group in
                  !group.isMinimized && group.windows.contains { $0.pid == pid }
              }),
              let id = engine.focusedOrMainWindowID(for: pid)
                  ?? engine.onScreenWindowFrames(excluding: []).first(where: { $0.pid == pid })?.id,
              let group = group(containing: id), !group.isMinimized,
              let index = group.windows.firstIndex(where: { $0.id == id && $0.pid == pid }),
              isGroupOnActiveSpace(group) else { return nil }
        return (group, index)
    }

    func frontmostGroup() -> TabGroup? {
        focusedMember()?.0
    }

    func syncPanelZOrderWithFrontmostGroupSoon() {
        guard !panelSyncScheduled else { return }
        panelSyncScheduled = true
        DispatchQueue.main.async { [weak self] in
            self?.panelSyncScheduled = false
            self?.syncPanelZOrderWithFrontmostGroup()
        }
    }

    func syncPanelZOrderWithFrontmostGroup() {
        let member = focusedMember()
        for group in groups where group !== member?.0 && group.panel.isVisible {
            group.panel.hide()
        }
        guard let (group, index) = member else { return }
        // The grace period applies only to changes within this group.
        if group.activeIndex != index, Date() >= group.focusRequestUntil {
            if activeMoveGroup === group { endTrackingActiveMove() }
            captureActiveFrame(in: group)
            group.activeIndex = index
            align(group.windows[index], in: group)
            group.viewModel.activeID = group.windows[index].id
        }
        markRecentlyUsed(group)
        positionPanel(for: group)
        group.panel.setForeground(true)
        group.panel.show()
    }

    func markRecentlyUsed(_ group: TabGroup) {
        mostRecentGroup = group
    }
}
