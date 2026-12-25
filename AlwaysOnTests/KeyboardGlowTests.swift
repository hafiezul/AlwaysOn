import XCTest
@testable import AlwaysOnTests

final class KeyboardGlowTests: XCTestCase {
    private final class FakeLight: KeyboardLight {
        var brightness: Float? = 0.35
        var writes: [Float] = []
        func setBrightness(_ level: Float) -> Bool {
            guard brightness != nil else { return false }
            writes.append(level)
            brightness = level
            return true
        }
    }

    private let suite = "KeyboardGlowTests"
    private var defaults: UserDefaults!
    private var light: FakeLight!
    private var glow: KeyboardGlow!
    private var clock: TimeInterval = 0
    private var onFrame: (() -> Void)?
    private var delayed: (due: TimeInterval, action: () -> Void)?

    override func setUp() {
        defaults = UserDefaults(suiteName: suite)
        defaults.removePersistentDomain(forName: suite)
        light = FakeLight()
        glow = makeGlow()
    }

    override func tearDown() { defaults.removePersistentDomain(forName: suite) }

    private func makeGlow() -> KeyboardGlow {
        KeyboardGlow(light: light, defaults: defaults, now: { [unowned self] in clock },
                     frameTimer: { [unowned self] frame in
                         onFrame = frame
                         return { [unowned self] in onFrame = nil }
                     },
                     delayTimer: { [unowned self] delay, action in
                         delayed = (clock + delay, action)
                         return { [unowned self] in delayed = nil }
                     })
    }

    private func run(_ seconds: TimeInterval) {
        for _ in 0..<Int((seconds * KeyboardGlow.framesPerSecond).rounded()) {
            clock += 1 / KeyboardGlow.framesPerSecond
            onFrame?()
            if let next = delayed, next.due <= clock {
                delayed = nil
                next.action()
            }
        }
    }

    func testPulsesSmoothlyWithoutReachingOff() {
        glow.start()
        run(60)
        let levels = [0.35] + light.writes
        XCTAssertEqual(levels.min()!, KeyboardGlow.restingLevel, accuracy: 0.0001)
        XCTAssertEqual(levels.max()!, 0.35, accuracy: 0.0001)
        // Each step is under 10% of the light at that moment
        XCTAssertTrue(zip(levels, levels.dropFirst()).allSatisfy { abs($1 / $0 - 1) < 0.1 })
    }

    func testSmallSwellThenBiggerSwell() {
        XCTAssertEqual(KeyboardGlow.swell(at: 0), 0, accuracy: 0.001)
        XCTAssertEqual(KeyboardGlow.swell(at: 1.1), 0.55, accuracy: 0.01)
        XCTAssertEqual(KeyboardGlow.swell(at: 2.9), 1, accuracy: 0.001)
        XCTAssertEqual(KeyboardGlow.swell(at: KeyboardGlow.swellDuration), 0, accuracy: 0.001)
    }

    func testNoFramesDuringThePause() {
        glow.start()
        run(KeyboardGlow.settleDuration + KeyboardGlow.swellDuration + 0.5)
        XCTAssertNil(onFrame)
        XCTAssertNotNil(delayed)
    }

    func testStopFadesBackFromAnywhere() {
        glow.start()
        run(5.2)
        let start = light.brightness!
        light.writes = []
        glow.stop()
        run(0.5)
        glow.stop()
        run(0.6)
        XCTAssertEqual(light.brightness!, 0.35, accuracy: 0.0001)
        XCTAssertTrue(light.writes.allSatisfy { $0 >= start - 0.0001 })
        XCTAssertFalse(glow.isGlowing)
        XCTAssertNil(onFrame)
        XCTAssertNil(delayed)
    }

    func testImmediateStopDuringThePause() {
        glow.start()
        run(7)
        glow.stop(immediately: true)
        XCTAssertEqual(light.brightness, 0.35)
        XCTAssertNil(delayed)
        XCTAssertFalse(glow.isGlowing)
    }

    func testLeavesALightTheUserTurnedOffOrChanged() {
        light.brightness = 0
        glow.start()
        XCTAssertFalse(glow.isGlowing)

        light.brightness = 0.35
        glow.start()
        run(3)
        light.brightness = 0.8
        run(1)
        XCTAssertFalse(glow.isGlowing)
        glow.stop()
        XCTAssertEqual(light.brightness, 0.8)
    }

    func testRestoresAfterACrash() {
        glow.start()
        run(3)
        onFrame = nil
        let relaunched = makeGlow()
        relaunched.restoreAfterCrash()
        XCTAssertEqual(light.brightness, 0.35)
        XCTAssertFalse(relaunched.isGlowing)
    }
}
