import XCTest
@testable import AlwaysOnTests

final class DisplayDimmerTests: XCTestCase {
    private final class FakeDisplay: DimmableDisplay {
        var brightness: Float? = 0.6
        var acceptsChanges = true
        var writes: [Float] = []
        var onInput: (() -> Void)?

        func setBrightness(_ level: Float) -> Bool {
            guard acceptsChanges, brightness != nil else { return false }
            writes.append(level)
            brightness = level
            return true
        }
        func startWatchingForInput(_ onInput: @escaping () -> Void) { self.onInput = onInput }
        func stopWatchingForInput() { onInput = nil }
    }

    private let suite = "DisplayDimmerTests"
    private var defaults: UserDefaults!
    private var display: FakeDisplay!
    private var dimmer: DisplayDimmer!
    private var clock: TimeInterval = 0
    private var onFrame: (() -> Void)?

    override func setUp() {
        defaults = UserDefaults(suiteName: suite)
        defaults.removePersistentDomain(forName: suite)
        display = FakeDisplay()
        dimmer = makeDimmer()
    }

    override func tearDown() { defaults.removePersistentDomain(forName: suite) }

    private func makeDimmer() -> DisplayDimmer {
        DisplayDimmer(display: display, defaults: defaults, now: { [unowned self] in clock },
                      frameTimer: { [unowned self] frame in
                          onFrame = frame
                          return { [unowned self] in onFrame = nil }
                      })
    }

    private func tick(awayMinutes: Double, dimAfter: DimAfter = .tenMinutes, canDim: Bool = true) {
        dimmer.update(awayFor: awayMinutes * 60, dimAfter: dimAfter, canDim: { canDim })
    }

    /// Runs frames at 60 a second
    private func run(_ seconds: TimeInterval) {
        for _ in 0..<Int((seconds * 60).rounded()) {
            clock += 1.0 / 60
            onFrame?()
        }
    }

    func testOffByDefault() {
        XCTAssertEqual(DimAfter(rawValue: defaults.integer(forKey: "dimDisplayAfterMinutes")), .never)
        tick(awayMinutes: 600, dimAfter: .never)
        XCTAssertNil(onFrame)
    }

    func testFadesInSmallStepsBothWays() {
        display.brightness = 1
        tick(awayMinutes: 10)
        run(9)
        XCTAssertEqual(display.brightness, 0)
        XCTAssertNil(onFrame, "no timer once dark")
        let out = [1] + display.writes
        XCTAssertTrue(zip(out, out.dropFirst()).allSatisfy { $0 >= $1 && $0 - $1 < 0.005 })

        display.writes = []
        display.onInput?()
        run(1.1)
        XCTAssertEqual(display.brightness, 1)
        XCTAssertNil(onFrame)
        let back = [0] + display.writes
        XCTAssertTrue(zip(back, back.dropFirst()).allSatisfy { $0 <= $1 && $1 - $0 < 0.03 })
    }

    func testStaysDarkThroughOwnInputAndDimsOncePerAbsence() {
        tick(awayMinutes: 9)
        XCTAssertNil(onFrame)
        tick(awayMinutes: 10)
        run(9)
        let writes = display.writes.count
        // AlwaysOn posts input at every one of these ticks
        for minute in 11...60 { tick(awayMinutes: Double(minute)); run(1) }
        XCTAssertEqual(display.writes.count, writes)

        display.onInput?()
        run(2)
        XCTAssertEqual(display.brightness, 0.6)
        XCTAssertFalse(dimmer.isDimmed)
        XCTAssertNil(display.onInput, "stops watching once restored")
        // The tick can still measure a long absence; that must not dim again
        tick(awayMinutes: 61)
        XCTAssertFalse(dimmer.isDimmed)
        tick(awayMinutes: 0)
        tick(awayMinutes: 10)
        XCTAssertTrue(dimmer.isDimmed)
    }

    func testReportsDarknessOnlyWhenFullyDark() {
        var events: [String] = []
        dimmer.onDark = { events.append("dark") }
        dimmer.onDarkEnded = { events.append($0 ? "ended at once" : "ended") }
        // Input halfway: never fully dark
        tick(awayMinutes: 10)
        run(4)
        display.onInput?()
        run(2)
        XCTAssertEqual(events, [])

        tick(awayMinutes: 0)
        tick(awayMinutes: 10)
        run(9)
        display.onInput?()
        run(2)
        XCTAssertEqual(events, ["dark", "ended"])

        tick(awayMinutes: 0)
        tick(awayMinutes: 10)
        run(9)
        display.brightness = nil
        dimmer.restore(immediately: true)
        XCTAssertEqual(events, ["dark", "ended", "dark", "ended at once"], "also with the lid closed")
    }

    func testInputDuringTheFadeOutTurnsItAround() {
        tick(awayMinutes: 10)
        run(4)
        let halfway = display.brightness!
        XCTAssertTrue(halfway > 0.1 && halfway < 0.5)
        display.writes = []
        display.onInput?()
        run(0.5)
        // A second trigger mustn't start the fade over
        tick(awayMinutes: 0)
        run(0.6)
        XCTAssertTrue(display.writes.allSatisfy { $0 >= halfway }, "never jumps or gets darker")
        XCTAssertEqual(display.brightness, 0.6)
        XCTAssertFalse(dimmer.isDimmed)
    }

    func testTheUsersOwnBrightnessWins() {
        // Brightened during the fade out
        tick(awayMinutes: 10)
        run(4)
        display.brightness = 0.8
        run(5)
        XCTAssertEqual(display.brightness, 0.8)
        XCTAssertFalse(dimmer.isDimmed)
        tick(awayMinutes: 11)
        XCTAssertFalse(dimmer.isDimmed, "not again in the same absence")

        // Brightened while dark, then other input
        tick(awayMinutes: 0)
        tick(awayMinutes: 10)
        run(9)
        display.brightness = 0.3
        display.onInput?()
        run(2)
        XCTAssertEqual(display.brightness, 0.3)
        XCTAssertFalse(dimmer.isDimmed)

        // Dimmed during the fade back in
        tick(awayMinutes: 0)
        tick(awayMinutes: 10)
        run(9)
        display.onInput?()
        run(0.7)
        display.brightness = 0.05
        run(1)
        XCTAssertEqual(display.brightness, 0.05)
        XCTAssertFalse(dimmer.isDimmed)
    }

    func testLeavesAnAlreadyDarkDisplayAlone() {
        display.brightness = 0
        tick(awayMinutes: 10)
        XCTAssertFalse(dimmer.isDimmed)
        XCTAssertNil(onFrame)
    }

    func testBlockedUntilNothingBlocksIt() {
        tick(awayMinutes: 20, canDim: false)
        XCTAssertFalse(dimmer.isDimmed)
        tick(awayMinutes: 21)
        XCTAssertTrue(dimmer.isDimmed)
    }

    func testImmediateRestoreSkipsAndReplacesAnyFade() {
        tick(awayMinutes: 10)
        run(4)
        dimmer.restore(immediately: true)
        XCTAssertEqual(display.brightness, 0.6)
        XCTAssertNil(onFrame)

        tick(awayMinutes: 0)
        tick(awayMinutes: 10)
        run(9)
        dimmer.restore()
        run(0.3)
        dimmer.restore(immediately: true)
        XCTAssertEqual(display.brightness, 0.6)
        XCTAssertNil(onFrame)
        XCTAssertFalse(dimmer.isDimmed)
    }

    func testRestoresAfterTheLidOpensAndAfterACrash() {
        tick(awayMinutes: 10)
        run(4)
        let partway = display.brightness
        display.brightness = nil
        run(1)
        XCTAssertNil(onFrame)
        dimmer.restore()
        XCTAssertTrue(dimmer.isDimmed, "keeps the level while the lid is closed")
        display.brightness = partway
        dimmer.restore()
        run(2)
        XCTAssertEqual(display.brightness, 0.6)

        tick(awayMinutes: 0)
        tick(awayMinutes: 10)
        run(9)
        let relaunched = makeDimmer()
        relaunched.restore()
        run(2)
        XCTAssertEqual(display.brightness, 0.6)
        XCTAssertFalse(relaunched.isDimmed)
    }
}
