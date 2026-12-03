import AppKit
import ApplicationServices

/// Accessibility-backed implementation of `WindowEngine`.
@MainActor
final class AXWindowEngine: WindowEngine {
    private let spaces = SpacesService()
    private let ownPID = ProcessInfo.processInfo.processIdentifier

    func onScreenWindowFrames(excluding: Set<WindowID>) -> [WindowFrame] {
        WindowServerSnapshot.onScreenWindows(excludingOwnPID: ownPID, excluding: excluding).compactMap { window in
            // Skip tiny utility/overlay windows that aren't meaningful drop targets.
            guard window.frame.width >= 80, window.frame.height >= 80 else { return nil }
            return WindowFrame(id: window.id, pid: window.pid, frame: window.frame)
        }
    }

    func managedWindow(from element: AXUIElement, pid: pid_t) -> ManagedWindow? {
        guard pid != ownPID, isStandardWindow(element) else { return nil }

        var resolved = CGWindowID(0)
        guard _AXUIElementGetWindow(element, &resolved) == .success,
              resolved != 0 else {
            return nil
        }

        let runningApp = NSRunningApplication(processIdentifier: pid)
        let title = copyStringAttribute(kAXTitleAttribute, from: element) ?? "Untitled"
        return ManagedWindow(
            id: resolved,
            pid: pid,
            element: element,
            title: title.isEmpty ? "Untitled" : title,
            appName: runningApp?.localizedName ?? "Unknown",
            appBundleID: runningApp?.bundleIdentifier
        )
    }

    func frame(of window: ManagedWindow) -> CGRect? {
        guard let position = copyCGPointAttribute(kAXPositionAttribute, from: window.element),
              let size = copyCGSizeAttribute(kAXSizeAttribute, from: window.element) else {
            return nil
        }

        return CoordinateConverter.appKitFrame(fromCG: CGRect(origin: position, size: size))
    }

    func windowServerFrame(of id: WindowID) -> CGRect? {
        WindowServerSnapshot.window(id: id)?.frame
    }

    func focusedOrMainWindowID(for pid: pid_t) -> WindowID? {
        let appElement = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(appElement, 1.0)

        if let focused = copyAXElementAttribute(kAXFocusedWindowAttribute, from: appElement),
           let id = windowID(for: focused) {
            return id
        }
        if let main = copyAXElementAttribute(kAXMainWindowAttribute, from: appElement),
           let id = windowID(for: main) {
            return id
        }
        return nil
    }

    func frontmostWindowID() -> WindowID? {
        WindowServerSnapshot.frontmostVisibleWindow(excludingOwnPID: ownPID)?.id
    }

    func candidateWindowElements(from element: AXUIElement, pid: pid_t) -> [AXUIElement] {
        var candidates = [element]
        let appElement = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(appElement, 1.0)

        if let focused = copyAXElementAttribute(kAXFocusedWindowAttribute, from: appElement) {
            candidates.append(focused)
        }
        if let main = copyAXElementAttribute(kAXMainWindowAttribute, from: appElement) {
            candidates.append(main)
        }
        return candidates
    }

    func setFrame(_ frame: CGRect, of window: ManagedWindow) {
        let cgFrame = CoordinateConverter.cgFrame(fromAppKit: frame)
        if copyCGPointAttribute(kAXPositionAttribute, from: window.element) != cgFrame.origin {
            setCGPointAttribute(kAXPositionAttribute, value: cgFrame.origin, on: window.element)
        }
        if copyCGSizeAttribute(kAXSizeAttribute, from: window.element) != cgFrame.size {
            setCGSizeAttribute(kAXSizeAttribute, value: cgFrame.size, on: window.element)
        }
        // macOS may have clamped the initial move using the pre-resize bounds.
        if copyCGPointAttribute(kAXPositionAttribute, from: window.element) != cgFrame.origin {
            setCGPointAttribute(kAXPositionAttribute, value: cgFrame.origin, on: window.element)
        }
    }

    func minimized(_ window: ManagedWindow) -> Bool? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(window.element, kAXMinimizedAttribute as CFString, &value) == .success else { return nil }
        return value as? Bool
    }

    func setMinimized(_ minimized: Bool, for window: ManagedWindow) -> Bool {
        if self.minimized(window) == minimized { return true }
        return AXUIElementSetAttributeValue(window.element, kAXMinimizedAttribute as CFString,
                                            minimized ? kCFBooleanTrue : kCFBooleanFalse) == .success
    }

    func visibleWindows() -> [ManagedWindow] {
        WindowServerSnapshot.onScreenWindows(excludingOwnPID: ownPID, excluding: []).compactMap { row in
            managedWindow(id: row.id, pid: row.pid, ownerInfo: row.ownerInfo)
        }
    }

    func raise(_ window: ManagedWindow) {
        AXUIElementPerformAction(window.element, kAXRaiseAction as CFString)
    }

    func activate(_ window: ManagedWindow) {
        guard let app = NSRunningApplication(processIdentifier: window.pid) else { return }
        // A nonactivating panel can be clicked while another process owns focus.
        // Raise the requested window once, without writing both the application
        // focus and the window focus attributes on every foreground handoff.
        let needsActivation = !app.isActive
        let needsMain = focusedOrMainWindowID(for: window.pid) != window.id
        if needsMain {
            AXUIElementSetAttributeValue(window.element, kAXMainAttribute as CFString, kCFBooleanTrue)
        }
        if needsActivation || needsMain || frontmostWindowID() != window.id { raise(window) }
        if needsActivation { app.activate(options: []) }
    }

    func liveness(of window: ManagedWindow) -> WindowLiveness {
        var resolved = CGWindowID(0)
        if _AXUIElementGetWindow(window.element, &resolved) == .success, resolved != 0 {
            return resolved == window.id ? .alive : .gone
        }
        // A locked session, Space transition or busy app can make AX temporarily
        // unreadable. Only a confirmed dead process or a reused ID proves loss.
        if kill(window.pid, 0) == -1 && errno == ESRCH { return .gone }
        if let owner = WindowServerSnapshot.window(id: window.id)?.pid, owner != window.pid {
            return .gone
        }
        return .unavailable
    }

    func refreshTitle(_ window: ManagedWindow) -> String {
        if let title = copyStringAttribute(kAXTitleAttribute, from: window.element), !title.isEmpty {
            window.title = title
        }
        return window.title
    }

    func spaceID(of window: ManagedWindow) -> UInt64? {
        return spaces.spaceID(forWindow: window.id)
    }

    func activeSpaceID() -> UInt64? { spaces.activeSpaceID() }

    func move(_ window: ManagedWindow, toSpaceOf reference: ManagedWindow) {
        spaces.move(window: window.id, toSpaceOf: reference.id)
    }

    private func managedWindow(id: WindowID, pid: pid_t, ownerInfo: [String: Any]) -> ManagedWindow? {
        let appElement = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(appElement, 1.0)

        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(appElement, kAXWindowsAttribute as CFString, &value) == .success,
              let elements = value as? [AXUIElement] else {
            return nil
        }

        for element in elements {
            var resolved = CGWindowID(0)
            guard _AXUIElementGetWindow(element, &resolved) == .success, resolved == id else {
                continue
            }
            guard isStandardWindow(element) else { return nil }

            let runningApp = NSRunningApplication(processIdentifier: pid)
            let title = copyStringAttribute(kAXTitleAttribute, from: element)
                ?? (ownerInfo[kCGWindowName as String] as? String)
                ?? "Untitled"
            let appName = runningApp?.localizedName
                ?? (ownerInfo[kCGWindowOwnerName as String] as? String)
                ?? "Unknown"

            return ManagedWindow(
                id: id,
                pid: pid,
                element: element,
                title: title.isEmpty ? "Untitled" : title,
                appName: appName,
                appBundleID: runningApp?.bundleIdentifier
            )
        }

        return nil
    }

    private func isStandardWindow(_ element: AXUIElement) -> Bool {
        guard copyStringAttribute(kAXRoleAttribute, from: element) == kAXWindowRole else {
            return false
        }
        var fullscreen: CFTypeRef?
        if AXUIElementCopyAttributeValue(element, "AXFullScreen" as CFString, &fullscreen) == .success,
           fullscreen as? Bool == true { return false }
        return copyStringAttribute(kAXSubroleAttribute, from: element) == kAXStandardWindowSubrole
    }

    private func copyStringAttribute(_ attribute: String, from element: AXUIElement) -> String? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success else {
            return nil
        }
        return value as? String
    }

    private func copyAXElementAttribute(_ attribute: String, from element: AXUIElement) -> AXUIElement? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success,
              let value,
              CFGetTypeID(value) == AXUIElementGetTypeID() else {
            return nil
        }
        return (value as! AXUIElement)
    }

    private func windowID(for element: AXUIElement) -> WindowID? {
        var resolved = CGWindowID(0)
        guard _AXUIElementGetWindow(element, &resolved) == .success,
              resolved != 0 else {
            return nil
        }
        return resolved
    }

    private func copyCGPointAttribute(_ attribute: String, from element: AXUIElement) -> CGPoint? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success,
              let value,
              CFGetTypeID(value) == AXValueGetTypeID() else {
            return nil
        }
        let axValue = value as! AXValue
        var point = CGPoint.zero
        return AXValueGetValue(axValue, .cgPoint, &point) ? point : nil
    }

    private func copyCGSizeAttribute(_ attribute: String, from element: AXUIElement) -> CGSize? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success,
              let value,
              CFGetTypeID(value) == AXValueGetTypeID() else {
            return nil
        }
        let axValue = value as! AXValue
        var size = CGSize.zero
        return AXValueGetValue(axValue, .cgSize, &size) ? size : nil
    }

    private func setCGPointAttribute(_ attribute: String, value: CGPoint, on element: AXUIElement) {
        var mutableValue = value
        guard let axValue = AXValueCreate(.cgPoint, &mutableValue) else { return }
        AXUIElementSetAttributeValue(element, attribute as CFString, axValue)
    }

    private func setCGSizeAttribute(_ attribute: String, value: CGSize, on element: AXUIElement) {
        var mutableValue = value
        guard let axValue = AXValueCreate(.cgSize, &mutableValue) else { return }
        AXUIElementSetAttributeValue(element, attribute as CFString, axValue)
    }

}
