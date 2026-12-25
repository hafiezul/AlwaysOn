import Foundation

/// How long the user must be away before the built-in display dims
enum DimAfter: Int, CaseIterable, Identifiable {
    case never = 0
    case fiveMinutes = 5
    case tenMinutes = 10
    case fifteenMinutes = 15
    case thirtyMinutes = 30
    case oneHour = 60

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .never: return "Never"
        case .oneHour: return "1 hour"
        default: return "\(rawValue) minutes"
        }
    }

    func isReached(awayFor away: TimeInterval) -> Bool {
        self != .never && away >= TimeInterval(rawValue) * 60
    }
}

/// The hardware side of dimming, replaceable in tests
protocol DimmableDisplay: AnyObject {
    /// The brightness from 0 to 1, nil when there is no display to dim
    var brightness: Float? { get }
    /// - Returns: whether the display took the new brightness
    func setBrightness(_ level: Float) -> Bool
    /// Calls back on the main queue at the user's input, never AlwaysOn's own
    func startWatchingForInput(_ onInput: @escaping () -> Void)
    func stopWatchingForInput()
}

/// Fades the backlight out while the user is away and back in at their first
/// input. It dims at most once per absence, so AlwaysOn's own input, or
/// anything else that happens while the user is away, can't make it flicker.
/// A brightness change by the user always wins: any fade stops there.
final class DisplayDimmer {
    /// Runs a closure for every frame until the returned closure is called
    typealias FrameTimer = (_ onFrame: @escaping () -> Void) -> (() -> Void)

    /// Seconds to fade out: slow enough not to catch the eye, and to notice
    /// and stop by touching anything
    static let fadeOutDuration: TimeInterval = 8
    /// Seconds to fade back in: smooth, without making the user wait
    static let fadeInDuration: TimeInterval = 1
    /// A brightness this far from the last one set here was set by someone
    /// else. The finest step of the brightness keys is 1/64.
    static let tolerance: Float = 0.01
    static let savedLevelKey = "brightnessBeforeDimming"

    private let display: DimmableDisplay
    private let defaults: UserDefaults
    private let now: () -> TimeInterval
    private let frameTimer: FrameTimer
    private var stopFrames: (() -> Void)?
    private var hasDimmedThisAbsence = false
    private var isRestoring = false
    /// Whether the fade out finished and nothing has ended the darkness yet
    private var isDark = false

    /// Called when the display has become fully dark
    var onDark: (() -> Void)?
    /// Called when the darkness ends, before any fade back
    var onDarkEnded: ((_ immediately: Bool) -> Void)?
    /// The brightness last set here; dark when an earlier launch dimmed
    private var lastSetLevel: Float = 0

    /// The brightness to go back to, nil while not dimmed. Kept in the
    /// defaults so a crash can't leave the display dark for good.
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

    init(display: DimmableDisplay, defaults: UserDefaults = .standard,
         now: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime },
         frameTimer: @escaping FrameTimer = DisplayDimmer.runLoopTimer) {
        self.display = display
        self.defaults = defaults
        self.now = now
        self.frameTimer = frameTimer
    }

    /// Whether the display is dark, or on its way there or back
    var isDimmed: Bool { savedLevel != nil }

    /// Runs at each simulation tick, so dimming needs no timer while it waits
    /// - Parameter canDim: asked only when the display would dim now
    func update(awayFor: TimeInterval, dimAfter: DimAfter, canDim: () -> Bool) {
        guard dimAfter.isReached(awayFor: awayFor) else {
            hasDimmedThisAbsence = false
            restore()
            return
        }
        guard !hasDimmedThisAbsence, !isDimmed, canDim() else { return }
        dim()
    }

    private func dim() {
        // Leave a display the user already turned all the way down alone
        guard let level = display.brightness, level > Self.tolerance else { return }
        savedLevel = level
        lastSetLevel = level
        hasDimmedThisAbsence = true
        display.startWatchingForInput { [weak self] in self?.restore() }
        fade(from: level, to: 0, duration: Self.fadeOutDuration) { [weak self] in
            self?.isDark = true
            self?.onDark?()
        }
    }

    /// Brings the brightness back; does nothing while not dimmed
    /// - Parameter immediately: skips the fade, for when there is no time for one
    func restore(immediately: Bool = false) {
        guard let level = savedLevel, immediately || !isRestoring else { return }
        endFade()
        display.stopWatchingForInput()
        if isDark {
            isDark = false
            onDarkEnded?(immediately)
        }
        // With the lid closed there is no display to restore; keep the level for later
        guard let current = display.brightness else { return }
        guard !wasChangedByUser(current) else { return finish() }
        if immediately {
            if display.setBrightness(level) { finish() }
        } else {
            isRestoring = true
            fade(from: current, to: level, duration: Self.fadeInDuration) { [weak self] in self?.finish() }
        }
    }

    /// Forgets the saved brightness, leaving the display as it is now
    private func finish() {
        endFade()
        display.stopWatchingForInput()
        savedLevel = nil
    }

    private func wasChangedByUser(_ current: Float) -> Bool {
        abs(current - lastSetLevel) > Self.tolerance
    }

    // MARK: - Fading

    private func fade(from start: Float, to end: Float, duration: TimeInterval, completion: @escaping () -> Void) {
        lastSetLevel = start
        let startedAt = now()
        stopFrames = frameTimer { [weak self] in
            guard let self else { return }
            // The lid closed: a later restore picks up from here
            guard let current = self.display.brightness else { return self.endFade() }
            guard !self.wasChangedByUser(current) else { return self.finish() }

            let progress = Float(min(max((self.now() - startedAt) / duration, 0), 1))
            // Ease in and out, so neither end of the fade is abrupt
            let eased = progress * progress * (3 - 2 * progress)
            let level = progress == 1 ? end : start + (end - start) * eased
            guard self.display.setBrightness(level) else { return self.endFade() }
            self.lastSetLevel = level
            if progress == 1 {
                self.endFade()
                completion()
            }
        }
    }

    private func endFade() {
        stopFrames?()
        stopFrames = nil
        isRestoring = false
    }

    /// 60 frames a second, only while a fade runs
    static func runLoopTimer(_ onFrame: @escaping () -> Void) -> (() -> Void) {
        runLoopTimer(framesPerSecond: 60, onFrame)
    }

    static func runLoopTimer(framesPerSecond: Double, _ onFrame: @escaping () -> Void) -> (() -> Void) {
        let timer = Timer(timeInterval: 1 / framesPerSecond, repeats: true) { _ in onFrame() }
        // Common modes keep the fade moving while a menu is open
        RunLoop.main.add(timer, forMode: .common)
        return { timer.invalidate() }
    }
}
