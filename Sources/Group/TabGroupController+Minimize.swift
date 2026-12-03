import AppKit

extension TabGroupController {
    func setGroupMinimized(_ minimized: Bool, group: TabGroup) {
        guard groups.contains(where: { $0 === group }), group.isMinimized != minimized else { return }
        if activeMoveGroup === group { endTrackingActiveMove() }
        group.isMinimized = minimized
        group.panel.hide()
        // Include inactive windows. Keeping their observers lets a native Dock
        // restore recover the original group, order and selected tab.
        let failed = group.windows.filter { !engine.setMinimized(minimized, for: $0) }
        if !failed.isEmpty {
            // Keep a menu recovery path if a window refuses to come back.
            if minimized {
                let pending = group.windows.filter { !engine.setMinimized(false, for: $0) && engine.minimized($0) == true }
                group.isMinimized = !pending.isEmpty
            } else {
                group.isMinimized = true
            }
            onFailure?("以下窗口暂未接受操作：" + failed.map(\.appName).joined(separator: "、") + "。可从菜单栏再次显示窗口组。")
        }
        if !group.isMinimized {
            applyLayout(for: group)
            if let active = group.activeWindow { engine.activate(active) }
            syncPanelZOrderWithFrontmostGroup()
        }
    }

    func releaseGroups() {
        endTrackingActiveMove()
        for group in groups {
            for window in group.windows {
                observer.unobserve(window.id)
                _ = engine.setMinimized(false, for: window)
                engine.setFrame(group.contentFrame, of: window)
            }
            group.panel.hide()
        }
        groups.removeAll()
    }
}
