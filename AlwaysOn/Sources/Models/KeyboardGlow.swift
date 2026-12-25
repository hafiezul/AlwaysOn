import Foundation

/// The hardware side of the glow, replaceable in tests
protocol KeyboardLight: AnyObject {
    /// The brightness from 0 to 1, nil when there is no light to control
    var brightness: Float? { get }
    /// - Returns: whether the keyboard took the new brightness
    func setBrightness(_ level: Float) -> Bool
}

/// Slowly pulses the keyboard light while the display is dark, so a dimmed Mac
/// doesn't look switched off: a small swell, a bigger one, then a pause.
/// If anything else changes the light, the glow ends and leaves it there.
final class KeyboardGlow {
    /// The resting glow. The light's lowest level is a visible jump from off,
    /// so the glow never goes all the way down.
    static let restingLevel: Float = 0.03
    /// A light turned down below this is left alone
    static let minimumLevel: Float = 0.05
    /// A brightness this far from the last one set here was set by someone else
    static let tolerance: Float = 0.01
    static let savedLevelKey = "keyboardLightBeforeGlow"

    /// Looks as smooth as 60 on the keyboard and costs less, which adds up over hours
    static let framesPerSecond: Double = 30
    static let settleDuration: TimeInterval = 2
    static let swellDuration: TimeInterval = 4.4
    static let pauseDuration: TimeInterval = 1.6
    static let returnDuration: TimeInterval = 1

    /// Runs a closure once after a delay unless the returned closure is called first
    typealias DelayTimer = (_ delay: TimeInterval, _ action: @escaping () -> Void) -> (() -> Void)

    private let light: KeyboardLight
    private let defaults: UserDefaults
    private let now: () -> TimeInterval
    private let frameTimer: DisplayDimmer.FrameTimer
    private let delayTimer: DelayTimer
    private var cancelTimer: (() -> Void)?
    private var lastSetLevel: Float = 0
    private var isReturning = false

    /// The brightness to go back to, nil while not glowing. Kept in the
    /// defaults so a crash can't leave the light at the resting glow.
    private var savedLevel: Float? {
        get { defaults.object(forKey: Self.savedLevelKey) as? Float }
        set {
            if let newValue {
                defaults.set(newValue, forKey: Self.savedLevelKey)
            } else {
                defaults.removeObject(forKey: Self.savedLevelKey)
            }
        }
    }

    init(light: KeyboardLight, defaults: UserDefaults = .standard,
         now: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime },
         frameTimer: @escaping DisplayDimmer.FrameTimer = { DisplayDimmer.runLoopTimer(framesPerSecond: KeyboardGlow.framesPerSecond, $0) },
         delayTimer: @escaping DelayTimer = KeyboardGlow.runLoopDelay) {
        self.light = light
        self.defaults = defaults
        self.now = now
        self.frameTimer = frameTimer
        self.delayTimer = delayTimer
    }

    /// Whether the light is pulsing, or on its way back
    var isGlowing: Bool { savedLevel != nil }

    func start() {
        guard !isGlowing, let level = light.brightness, level >= Self.minimumLevel else { return }
        savedLevel = level
        lastSetLevel = level
        animate(for: Self.settleDuration, level: { Self.level(1 - Self.eased($0 / Self.settleDuration), peak: level) },
                completion: { [weak self] in self?.swell(peak: level) })
    }

    /// Brings the light back to where it was; does nothing while not glowing
    /// - Parameter immediately: skips the fade, for when there is no time for one
    func stop(immediately: Bool = false) {
        guard let level = savedLevel, immediately || !isReturning else { return }
        cancel()
        guard let current = light.brightness, !wasChangedByUser(current) else { return finish() }
        guard !immediately else {
            _ = light.setBrightness(level)
            return finish()
        }
        isReturning = true
        animate(for: Self.returnDuration,
                level: { current * pow(level / current, Self.eased($0 / Self.returnDuration)) },
                completion: { [weak self] in self?.finish() })
    }

    /// Undoes a glow that an earlier launch didn't get to end
    func restoreAfterCrash() {
        guard let level = savedLevel else { return }
        // The crash can have come at any point of a swell, all below the saved level
        if let current = light.brightness, current < level { _ = light.setBrightness(level) }
        savedLevel = nil
    }

    private func finish() {
        cancel()
        savedLevel = nil
    }

    private func cancel() {
        cancelTimer?()
        cancelTimer = nil
        isReturning = false
    }

    private func wasChangedByUser(_ current: Float) -> Bool {
        abs(current - lastSetLevel) > Self.tolerance
    }

    // MARK: - Animation

    /// One small and one bigger swell, then a pause without any timer frames
    private func swell(peak: Float) {
        animate(for: Self.swellDuration, level: { Self.level(Self.swell(at: $0), peak: peak) }, completion: { [weak self] in
            guard let self else { return }
            self.cancelTimer = self.delayTimer(Self.pauseDuration) { [weak self] in self?.swell(peak: peak) }
        })
    }

    private func animate(for duration: TimeInterval, level: @escaping (TimeInterval) -> Float, completion: @escaping () -> Void) {
        let startedAt = now()
        cancelTimer = frameTimer { [weak self] in
            guard let self else { return }
            guard let current = self.light.brightness, !self.wasChangedByUser(current) else { return self.finish() }
            let elapsed = min(max(self.now() - startedAt, 0), duration)
            let next = level(elapsed)
            guard self.light.setBrightness(next) else { return self.finish() }
            self.lastSetLevel = next
            if elapsed >= duration {
                self.cancelTimer?()
                self.cancelTimer = nil
                completion()
            }
        }
    }

    /// How far up the glow is, from 0 to 1, `time` seconds into the swells
    static func swell(at time: TimeInterval) -> Float {
        func bump(at center: TimeInterval, width: TimeInterval) -> Float {
            let distance = abs(time - center) / width
            return distance >= 1 ? 0 : Float(0.5 + 0.5 * cos(.pi * distance))
        }
        return 0.55 * bump(at: 1.1, width: 1.1) + bump(at: 2.9, width: 1.5)
    }

    /// Equal steps of `progress` look equal to the eye, which judges light by ratio
    private static func level(_ progress: Float, peak: Float) -> Float {
        restingLevel * pow(peak / restingLevel, min(max(progress, 0), 1))
    }

    private static func eased(_ progress: TimeInterval) -> Float {
        let clamped = Float(min(max(progress, 0), 1))
        return clamped * clamped * (3 - 2 * clamped)
    }

    static func runLoopDelay(_ delay: TimeInterval, _ action: @escaping () -> Void) -> (() -> Void) {
        let timer = Timer(timeInterval: delay, repeats: false) { _ in action() }
        timer.tolerance = delay * 0.1
        RunLoop.main.add(timer, forMode: .common)
        return { timer.invalidate() }
    }
}
