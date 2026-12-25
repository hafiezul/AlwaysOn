import AppKit
import CoreGraphics

/// The Mac's built-in display. macOS has no public API for its brightness, so
/// this looks up the private DisplayServices functions at run time. If a macOS
/// update removes them, there is no display to dim and nothing else changes.
final class BuiltInDisplay: DimmableDisplay {
    private typealias GetBrightness = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
    private typealias SetBrightness = @convention(c) (CGDirectDisplayID, Float) -> Int32

    private static let functions: (get: GetBrightness, set: SetBrightness)? = {
        let path = "/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices"
        guard let library = dlopen(path, RTLD_LAZY),
              let get = dlsym(library, "DisplayServicesGetBrightness"),
              let set = dlsym(library, "DisplayServicesSetBrightness") else { return nil }
        return (unsafeBitCast(get, to: GetBrightness.self), unsafeBitCast(set, to: SetBrightness.self))
    }()

    private var monitors: [Any] = []

    deinit { stopWatchingForInput() }

    /// Looked up each time, because closing the lid takes the display away
    private var displayID: CGDirectDisplayID? {
        var ids = [CGDirectDisplayID](repeating: 0, count: 16)
        var count: UInt32 = 0
        guard CGGetOnlineDisplayList(UInt32(ids.count), &ids, &count) == .success else { return nil }
        return ids.prefix(Int(count)).first { CGDisplayIsBuiltin($0) != 0 }
    }

    var brightness: Float? {
        guard let displayID, let functions = Self.functions else { return nil }
        var level: Float = 0
        guard functions.get(displayID, &level) == 0, level.isFinite else { return nil }
        return level
    }

    func setBrightness(_ level: Float) -> Bool {
        guard let displayID, let functions = Self.functions else { return false }
        return functions.set(displayID, level) == 0
    }

    // MARK: - Input

    /// Installed only while the display is dimmed, so it costs nothing in normal use
    func startWatchingForInput(_ onInput: @escaping () -> Void) {
        stopWatchingForInput()
        let events: NSEvent.EventTypeMask = [
            .mouseMoved, .leftMouseDown, .rightMouseDown, .otherMouseDown, .leftMouseDragged,
            .rightMouseDragged, .otherMouseDragged, .scrollWheel, .keyDown, .flagsChanged
        ]
        // The global monitor sees input for other apps, the local one for AlwaysOn
        if let monitor = NSEvent.addGlobalMonitorForEvents(matching: events, handler: { event in
            if !Self.isOwnInput(event) { onInput() }
        }) { monitors.append(monitor) }
        if let monitor = NSEvent.addLocalMonitorForEvents(matching: events, handler: { event in
            if !Self.isOwnInput(event) { onInput() }
            return event
        }) { monitors.append(monitor) }
    }

    func stopWatchingForInput() {
        monitors.forEach(NSEvent.removeMonitor)
        monitors = []
    }

    /// macOS stamps posted events with the process that posted them
    private static func isOwnInput(_ event: NSEvent) -> Bool {
        event.cgEvent?.getIntegerValueField(.eventSourceUnixProcessID) == Int64(getpid())
    }
}
