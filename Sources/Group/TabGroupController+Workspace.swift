import AppKit

extension TabGroupController {
    func observeSpaceChanges() {
        for name in [NSWorkspace.screensDidWakeNotification, NSWorkspace.sessionDidBecomeActiveNotification] {
            NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(sessionReturned),
                                                               name: name, object: nil)
        }
        DistributedNotificationCenter.default().addObserver(self, selector: #selector(sessionReturned),
            name: Notification.Name("com.apple.screenIsUnlocked"), object: nil)
        NSWorkspace.shared.notificationCenter.addObserver(
            self,
            selector: #selector(activeSpaceChanged),
            name: NSWorkspace.activeSpaceDidChangeNotification,
            object: nil
        )
    }

    @objc func sessionReturned() {
        syncPanelZOrderWithFrontmostGroupSoon()
        // Focus may settle after the wake/unlock notification.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            self?.syncPanelZOrderWithFrontmostGroup()
        }
    }

    func observeApplicationChanges() {
        NSWorkspace.shared.notificationCenter.addObserver(
            self,
            selector: #selector(applicationDidActivate(_:)),
            name: NSWorkspace.didActivateApplicationNotification,
            object: nil
        )
        NSWorkspace.shared.notificationCenter.addObserver(
            self,
            selector: #selector(applicationDidLaunch(_:)),
            name: NSWorkspace.didLaunchApplicationNotification,
            object: nil
        )
        NSWorkspace.shared.notificationCenter.addObserver(
            self,
            selector: #selector(applicationDidTerminate(_:)),
            name: NSWorkspace.didTerminateApplicationNotification,
            object: nil
        )
    }

    @objc func applicationDidTerminate(_ notification: Notification) {
        guard let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else {
            return
        }
        let pid = app.processIdentifier
        for group in groups {
            for window in group.windows where window.pid == pid {
                remove(window.id, from: group, keepWindowObserved: false)
            }
        }
    }

    func pruneDeadWindows() {
        for group in groups {
            for window in group.windows where engine.liveness(of: window) == .gone {
                remove(window.id, from: group, keepWindowObserved: false)
            }
        }
    }

    @objc func activeSpaceChanged() {
        pruneDeadWindows()
        for group in groups {
            if isGroupOnActiveSpace(group) {
                applyLayout(for: group)
            } else {
                group.panel.hide()
            }
        }
    }

    @objc func applicationDidActivate(_ notification: Notification) {
        syncPanelZOrderWithFrontmostGroup()
        pruneDeadWindows()
        syncPanelZOrderWithFrontmostGroupSoon()
        // Some apps announce activation before their focused window or z-order
        // changes, without sending another notification once it settles.
        guard let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
              groups.contains(where: { $0.windows.contains { $0.pid == app.processIdentifier } }) else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
            guard let self, self.engine.frontmostApplicationPID == app.processIdentifier else { return }
            self.syncPanelZOrderWithFrontmostGroup()
        }
    }

    @objc func applicationDidLaunch(_ notification: Notification) {
        guard autoAddNewWindowsToStack,
              let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else {
            return
        }
        observeAppForWindowCreation(app)
    }

    func isGroupOnActiveSpace(_ group: TabGroup) -> Bool {
        guard let groupSpace = group.spaceID,
              let activeSpace = engine.activeSpaceID() else {
            return true
        }
        return groupSpace == activeSpace
    }
}
