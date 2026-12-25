import Foundation

/// The built-in keyboard's light. macOS has no public API for it, so this looks
/// up the private CoreBrightness client at run time, and only once it's needed.
/// If a macOS update removes it, there is no light to control and nothing else
/// changes. The whole keyboard is one light with one brightness.
final class BuiltInKeyboardLight: KeyboardLight {
    private typealias CopyIDs = @convention(c) (NSObject, Selector) -> Unmanaged<NSArray>?
    private typealias IsBuiltIn = @convention(c) (NSObject, Selector, UInt64) -> Bool
    private typealias GetBrightness = @convention(c) (NSObject, Selector, UInt64) -> Float
    private typealias SetBrightness = @convention(c) (NSObject, Selector, Float, Int32, Bool, UInt64) -> Bool

    private struct Client {
        let object: NSObject
        let keyboard: UInt64
        let get: GetBrightness
        let set: SetBrightness
    }

    private static let getSelector = NSSelectorFromString("brightnessForKeyboard:")
    private static let setSelector = NSSelectorFromString("setBrightness:fadeSpeed:commit:forKeyboard:")

    private lazy var client: Client? = {
        let copyIDs = NSSelectorFromString("copyKeyboardBacklightIDs")
        let isBuiltIn = NSSelectorFromString("isKeyboardBuiltIn:")
        guard dlopen("/System/Library/PrivateFrameworks/CoreBrightness.framework/CoreBrightness", RTLD_LAZY) != nil,
              let type = NSClassFromString("KeyboardBrightnessClient") as? NSObject.Type else { return nil }
        let object = type.init()
        guard [copyIDs, isBuiltIn, Self.getSelector, Self.setSelector].allSatisfy(object.responds(to:)),
              let ids = unsafeBitCast(object.method(for: copyIDs), to: CopyIDs.self)(object, copyIDs)?
                .takeRetainedValue() as? [NSNumber] else { return nil }
        let check = unsafeBitCast(object.method(for: isBuiltIn), to: IsBuiltIn.self)
        guard let keyboard = ids.map(\.uint64Value).first(where: { check(object, isBuiltIn, $0) }) else { return nil }
        return Client(object: object, keyboard: keyboard,
                      get: unsafeBitCast(object.method(for: Self.getSelector), to: GetBrightness.self),
                      set: unsafeBitCast(object.method(for: Self.setSelector), to: SetBrightness.self))
    }()

    var brightness: Float? {
        guard let client else { return nil }
        let level = client.get(client.object, Self.getSelector, client.keyboard)
        return level.isFinite && level >= 0 ? level : nil
    }

    func setBrightness(_ level: Float) -> Bool {
        guard let client else { return false }
        // Not committed: the user's own setting stays what macOS remembers
        return client.set(client.object, Self.setSelector, level, 0, false, client.keyboard)
    }
}
