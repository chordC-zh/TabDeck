import AppKit

/// Observe the start of a native drag so grouped windows can follow a resize.
@MainActor
final class DragMonitor {
    var onNativeDrag: ((CGPoint) -> Void)?
    private var monitor: Any?
    private var downPoint: CGPoint?

    func start() {
        guard monitor == nil else { return }
        monitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .leftMouseDragged]) { [weak self] event in
            MainActor.assumeIsolated { self?.observe(event) }
        }
    }

    func observe(_ event: NSEvent) {
        if event.type == .leftMouseDown {
            downPoint = event.cgEvent.map { CoordinateConverter.appKitPoint(fromCG: $0.location) }
        } else if event.type == .leftMouseDragged, let point = downPoint {
            downPoint = nil
            if !event.modifierFlags.contains(.command) { onNativeDrag?(point) }
        }
    }

    deinit {
        if let monitor { NSEvent.removeMonitor(monitor) }
    }
}
