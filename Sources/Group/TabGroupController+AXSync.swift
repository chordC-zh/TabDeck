import AppKit
import ApplicationServices

extension TabGroupController {
    func observeWindows(in group: TabGroup) {
        for window in group.windows {
            observer.observe(window)
        }
    }

    func handleWindowNotification(id: WindowID, notification: String) {
        guard !isApplyingLayout, let group = group(containing: id) else { return }

        switch notification {
        case kAXWindowMiniaturizedNotification, kAXWindowDeminiaturizedNotification:
            guard let window = group.windows.first(where: { $0.id == id }),
                  let minimized = engine.minimized(window) else { return }
            // AX may deliver notifications after a subsequent minimize/restore.
            if minimized && notification == kAXWindowMiniaturizedNotification && !group.isMinimized {
                setGroupMinimized(true, group: group)
            } else if !minimized && notification == kAXWindowDeminiaturizedNotification && group.isMinimized {
                setGroupMinimized(false, group: group)
            }
        case kAXUIElementDestroyedNotification:
            remove(id, from: group, keepWindowObserved: false)

        case kAXMovedNotification, kAXResizedNotification:
            guard !group.isMinimized, group.activeWindow?.id == id,
                  isGroupOnActiveSpace(group) else {
                return
            }
            captureActiveFrame(in: group)
            beginTrackingActiveMove(for: group)

        default:
            break
        }
    }

    func beginTrackingActiveMove(for group: TabGroup) {
        activeMoveGroup = group
        activeMoveDeadline = Date().addingTimeInterval(0.2)
        guard activeMoveTimer == nil else { return }
        activeMoveTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 120.0, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tickActiveMove() }
        }
    }

    func tickActiveMove() {
        guard let group = activeMoveGroup, !group.isMinimized, group.activeWindow != nil,
              Date() <= activeMoveDeadline else {
            endTrackingActiveMove()
            return
        }
        captureActiveFrame(in: group)
    }

    func endTrackingActiveMove() {
        activeMoveTimer?.invalidate()
        activeMoveTimer = nil
        activeMoveGroup = nil
    }
}
