import XCTest
@testable import AlwaysOnTests

final class WorkScheduleTests: XCTestCase {
    private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int) -> Date {
        var components = DateComponents()
        components.year = year
        components.month = month
        components.day = day
        components.hour = hour
        components.minute = minute
        return Calendar.current.date(from: components)!
    }

    func testDisabledScheduleIsNeverWithinSchedule() {
        let schedule = WorkSchedule(isEnabled: false)

        XCTAssertFalse(schedule.isWithinSchedule(on: date(2026, 3, 9, 12, 0)))
    }

    func testWindowIsInclusiveAtStartAndExclusiveAtEnd() {
        let schedule = WorkSchedule(
            isEnabled: true,
            activeDays: [2, 3, 4, 5, 6],
            startTimeMinutes: 9 * 60,
            endTimeMinutes: 17 * 60
        )

        XCTAssertTrue(schedule.isWithinSchedule(on: date(2026, 3, 9, 9, 0)))
        XCTAssertTrue(schedule.isWithinSchedule(on: date(2026, 3, 9, 16, 59)))
        XCTAssertFalse(schedule.isWithinSchedule(on: date(2026, 3, 9, 17, 0)))
        XCTAssertFalse(schedule.isWithinSchedule(on: date(2026, 3, 9, 8, 59)))
    }

    func testInactiveDaysAreExcluded() {
        let weekdaySchedule = WorkSchedule(
            isEnabled: true,
            activeDays: [2, 3, 4, 5, 6],
            startTimeMinutes: 9 * 60,
            endTimeMinutes: 17 * 60
        )

        let saturday = date(2026, 3, 14, 12, 0)
        let sunday = date(2026, 3, 15, 12, 0)

        XCTAssertFalse(weekdaySchedule.isWithinSchedule(on: saturday))
        XCTAssertFalse(weekdaySchedule.isWithinSchedule(on: sunday))
    }

    func testInitializationClampsToValidTimeRange() {
        let collapsed = WorkSchedule(startTimeMinutes: 600, endTimeMinutes: 600)
        XCTAssertEqual(collapsed.startTimeMinutes, 600)
        XCTAssertEqual(collapsed.endTimeMinutes, 601)

        let overnight = WorkSchedule(startTimeMinutes: 900, endTimeMinutes: 300)
        XCTAssertEqual(overnight.startTimeMinutes, 900)
        XCTAssertEqual(overnight.endTimeMinutes, 300)

        let overflown = WorkSchedule(startTimeMinutes: 2000, endTimeMinutes: 3000)
        XCTAssertEqual(overflown.startTimeMinutes, 1438)
        XCTAssertEqual(overflown.endTimeMinutes, 1439)
    }

    func testCodableRoundTripPreservesSchedule() throws {
        let schedule = WorkSchedule(
            isEnabled: true,
            activeDays: [1, 3, 7],
            startTimeMinutes: 570,
            endTimeMinutes: 1080
        )

        let data = try JSONEncoder().encode(schedule)
        let decoded = try JSONDecoder().decode(WorkSchedule.self, from: data)

        XCTAssertEqual(decoded, schedule)
    }

    func testActiveDaysDescriptionMatchesCommonPatterns() {
        var schedule = WorkSchedule.default
        schedule.activeDays = [2, 3, 4, 5, 6]
        XCTAssertEqual(schedule.activeDaysDescription, "Weekdays")

        schedule.activeDays = [1, 7]
        XCTAssertEqual(schedule.activeDaysDescription, "Weekends")

        schedule.activeDays = []
        XCTAssertEqual(schedule.activeDaysDescription, "No days selected")
    }

    // MARK: - Next transition

    private var weekdayNineToFive: WorkSchedule {
        WorkSchedule(isEnabled: true, activeDays: [2, 3, 4, 5, 6], startTimeMinutes: 9 * 60, endTimeMinutes: 17 * 60)
    }

    func testNextTransitionBeforeStartIsTodaysStart() {
        // 2026-03-09 is a Monday
        XCTAssertEqual(weekdayNineToFive.nextTransition(after: date(2026, 3, 9, 7, 30)), date(2026, 3, 9, 9, 0))
    }

    func testNextTransitionDuringHoursIsTodaysEnd() {
        XCTAssertEqual(weekdayNineToFive.nextTransition(after: date(2026, 3, 9, 9, 0)), date(2026, 3, 9, 17, 0))
        XCTAssertEqual(weekdayNineToFive.nextTransition(after: date(2026, 3, 9, 16, 59)), date(2026, 3, 9, 17, 0))
    }

    func testNextTransitionAfterHoursSkipsToNextActiveDay() {
        XCTAssertEqual(weekdayNineToFive.nextTransition(after: date(2026, 3, 9, 17, 0)), date(2026, 3, 10, 9, 0))
        // Friday evening skips the weekend
        XCTAssertEqual(weekdayNineToFive.nextTransition(after: date(2026, 3, 13, 18, 0)), date(2026, 3, 16, 9, 0))
    }

    func testNextTransitionAgreesWithWithinScheduleAcrossAWeek() {
        let schedule = weekdayNineToFive
        var moment = date(2026, 3, 8, 0, 0)
        let end = date(2026, 3, 15, 0, 0)
        while moment < end {
            guard let transition = schedule.nextTransition(after: moment) else { return XCTFail("no transition") }
            XCTAssertGreaterThan(transition, moment)
            // State holds until the transition and flips exactly at it
            XCTAssertEqual(schedule.isWithinSchedule(on: transition.addingTimeInterval(-1)), schedule.isWithinSchedule(on: moment))
            XCTAssertNotEqual(schedule.isWithinSchedule(on: transition), schedule.isWithinSchedule(on: moment))
            moment = transition
        }
    }

    func testNextTransitionIsNilWhenScheduleNeverChanges() {
        XCTAssertNil(WorkSchedule(isEnabled: false).nextTransition(after: date(2026, 3, 9, 12, 0)))
        XCTAssertNil(WorkSchedule(isEnabled: true, activeDays: []).nextTransition(after: date(2026, 3, 9, 12, 0)))
    }

    // MARK: - Menu hint

    func testMenuHintDuringHoursNamesTheEnd() {
        let hint = weekdayNineToFive.menuHint(now: date(2026, 3, 9, 10, 0))
        XCTAssertEqual(hint, "Work hours until \(date(2026, 3, 9, 17, 0).formatted(date: .omitted, time: .shortened))")
    }

    func testMenuHintNamesTodayTomorrowOrWeekday() {
        let nine = { (day: Int) in self.date(2026, 3, day, 9, 0).formatted(date: .omitted, time: .shortened) }
        XCTAssertEqual(weekdayNineToFive.menuHint(now: date(2026, 3, 9, 7, 0)), "Work hours start today at \(nine(9))")
        XCTAssertEqual(weekdayNineToFive.menuHint(now: date(2026, 3, 9, 18, 0)), "Work hours start tomorrow at \(nine(10))")
        let monday = date(2026, 3, 16, 9, 0).formatted(.dateTime.weekday(.wide))
        XCTAssertEqual(weekdayNineToFive.menuHint(now: date(2026, 3, 13, 18, 0)), "Work hours start \(monday) at \(nine(16))")
    }

    func testMenuHintIsNilWhenDisabled() {
        XCTAssertNil(WorkSchedule(isEnabled: false).menuHint(now: date(2026, 3, 9, 10, 0)))
    }

    // MARK: - Custom hours, breaks, and days off

    func testCustomHoursReplaceDefaultForThatDay() {
        var schedule = weekdayNineToFive
        // Friday 9:00-13:00
        schedule.setHours(MinuteRange(startMinutes: 9 * 60, endMinutes: 13 * 60), forWeekday: 6)
        XCTAssertTrue(schedule.isWithinSchedule(on: date(2026, 3, 13, 12, 59)))
        XCTAssertFalse(schedule.isWithinSchedule(on: date(2026, 3, 13, 13, 0)))
        XCTAssertTrue(schedule.isWithinSchedule(on: date(2026, 3, 12, 16, 0)), "Thursday keeps the default")
        XCTAssertEqual(schedule.nextTransition(after: date(2026, 3, 13, 10, 0)), date(2026, 3, 13, 13, 0))

        schedule.setHours(nil, forWeekday: 6)
        XCTAssertTrue(schedule.isWithinSchedule(on: date(2026, 3, 13, 16, 0)))
        XCTAssertFalse(schedule.hasCustomHours(forWeekday: 6))
    }

    func testSetHoursValidatesTheRange() {
        var schedule = weekdayNineToFive
        schedule.setHours(MinuteRange(startMinutes: 900, endMinutes: 900), forWeekday: 2)
        XCTAssertEqual(schedule.hours(forWeekday: 2), MinuteRange(startMinutes: 900, endMinutes: 901))
        schedule.setHours(MinuteRange(startMinutes: 900, endMinutes: 5000), forWeekday: 2)
        XCTAssertEqual(schedule.hours(forWeekday: 2), MinuteRange(startMinutes: 900, endMinutes: 1439))
    }

    func testBreakSplitsTheDay() {
        var schedule = weekdayNineToFive
        schedule.breakTime = MinuteRange(startMinutes: 12 * 60, endMinutes: 13 * 60)
        let monday = date(2026, 3, 9, 0, 0)
        XCTAssertEqual(schedule.windows(on: monday), [MinuteRange(startMinutes: 540, endMinutes: 720),
                                                      MinuteRange(startMinutes: 780, endMinutes: 1020)])
        XCTAssertTrue(schedule.isWithinSchedule(on: date(2026, 3, 9, 11, 59)))
        XCTAssertFalse(schedule.isWithinSchedule(on: date(2026, 3, 9, 12, 30)))
        XCTAssertTrue(schedule.isWithinSchedule(on: date(2026, 3, 9, 13, 0)))
        XCTAssertEqual(schedule.nextTransition(after: date(2026, 3, 9, 10, 0)), date(2026, 3, 9, 12, 0))
        XCTAssertEqual(schedule.nextTransition(after: date(2026, 3, 9, 12, 0)), date(2026, 3, 9, 13, 0))
        XCTAssertEqual(schedule.workdayEnd(on: monday), date(2026, 3, 9, 17, 0))
    }

    func testBreakOutsideHoursChangesNothing() {
        var schedule = weekdayNineToFive
        schedule.breakTime = MinuteRange(startMinutes: 18 * 60, endMinutes: 19 * 60)
        XCTAssertEqual(schedule.windows(on: date(2026, 3, 9, 0, 0)), [MinuteRange(startMinutes: 540, endMinutes: 1020)])
    }

    func testBreakAtTheStartTrimsTheDay() {
        var schedule = weekdayNineToFive
        schedule.breakTime = MinuteRange(startMinutes: 8 * 60, endMinutes: 10 * 60)
        XCTAssertEqual(schedule.windows(on: date(2026, 3, 9, 0, 0)), [MinuteRange(startMinutes: 600, endMinutes: 1020)])
    }

    func testSkippedDayHasNoHoursAndTransitionsSkipIt() {
        var schedule = weekdayNineToFive
        schedule.setSkipped(true, on: date(2026, 3, 10, 15, 0))
        XCTAssertTrue(schedule.isSkipped(date(2026, 3, 10, 0, 0)))
        XCTAssertFalse(schedule.isWithinSchedule(on: date(2026, 3, 10, 12, 0)))
        XCTAssertEqual(schedule.nextTransition(after: date(2026, 3, 9, 18, 0)), date(2026, 3, 11, 9, 0))

        schedule.setSkipped(false, on: date(2026, 3, 10, 8, 0))
        XCTAssertTrue(schedule.isWithinSchedule(on: date(2026, 3, 10, 12, 0)))
    }

    func testTransitionsReachPastALongHoliday() {
        var schedule = weekdayNineToFive
        var day = date(2026, 3, 9, 12, 0)
        for _ in 0..<21 {
            schedule.setSkipped(true, on: day)
            day = Calendar.current.date(byAdding: .day, value: 1, to: day)!
        }
        // Three weeks off from Monday 9 March; back on Monday 30 March
        XCTAssertEqual(schedule.nextTransition(after: date(2026, 3, 9, 8, 0)), date(2026, 3, 30, 9, 0))
    }

    func testPruneDropsOnlyPastDays() {
        var schedule = weekdayNineToFive
        schedule.setSkipped(true, on: date(2026, 3, 2, 12, 0))
        schedule.setSkipped(true, on: date(2026, 3, 9, 12, 0))
        schedule.setSkipped(true, on: date(2026, 3, 20, 12, 0))
        schedule.pruneSkippedDays(before: date(2026, 3, 9, 18, 0))
        XCTAssertEqual(schedule.skippedDays, ["2026-03-09", "2026-03-20"])
    }

    func testMenuHintMentionsSkippedTodayAndBreaks() {
        var schedule = weekdayNineToFive
        schedule.setSkipped(true, on: date(2026, 3, 9, 0, 0))
        let nine = date(2026, 3, 10, 9, 0).formatted(date: .omitted, time: .shortened)
        XCTAssertEqual(schedule.menuHint(now: date(2026, 3, 9, 10, 0)), "Skipping today · Work hours start tomorrow at \(nine)")

        var withBreak = weekdayNineToFive
        withBreak.breakTime = MinuteRange(startMinutes: 12 * 60, endMinutes: 13 * 60)
        let noon = date(2026, 3, 9, 12, 0).formatted(date: .omitted, time: .shortened)
        XCTAssertEqual(withBreak.menuHint(now: date(2026, 3, 9, 10, 0)), "Work hours until \(noon), then a break")
        let five = date(2026, 3, 9, 17, 0).formatted(date: .omitted, time: .shortened)
        XCTAssertEqual(withBreak.menuHint(now: date(2026, 3, 9, 14, 0)), "Work hours until \(five)")
    }

    func testNewFieldsRoundTripAndOldSchedulesStillDecode() throws {
        var schedule = weekdayNineToFive
        schedule.setHours(MinuteRange(startMinutes: 600, endMinutes: 900), forWeekday: 6)
        schedule.breakTime = MinuteRange(startMinutes: 720, endMinutes: 780)
        schedule.setSkipped(true, on: date(2026, 12, 25, 12, 0))
        schedule.endsOpenSessions = true
        let decoded = try JSONDecoder().decode(WorkSchedule.self, from: JSONEncoder().encode(schedule))
        XCTAssertEqual(decoded, schedule)

        let legacy = #"{"isEnabled":true,"activeDays":[2,3],"startTimeMinutes":540,"endTimeMinutes":1020}"#
        let old = try JSONDecoder().decode(WorkSchedule.self, from: Data(legacy.utf8))
        XCTAssertEqual(old.customHours, [])
        XCTAssertNil(old.breakTime)
        XCTAssertEqual(old.skippedDays, [])
        XCTAssertEqual(old.activeDays, [2, 3])
        XCTAssertFalse(old.endsOpenSessions)
    }

    func testIsBreakOnlyBetweenPeriodsOfOneShift() {
        var schedule = weekdayNineToFive
        schedule.breakTime = MinuteRange(startMinutes: 720, endMinutes: 780)
        XCTAssertFalse(schedule.isBreak(at: date(2026, 3, 9, 8, 0)))
        XCTAssertFalse(schedule.isBreak(at: date(2026, 3, 9, 11, 0)))
        XCTAssertTrue(schedule.isBreak(at: date(2026, 3, 9, 12, 0)))
        XCTAssertFalse(schedule.isBreak(at: date(2026, 3, 9, 13, 0)))
        XCTAssertFalse(schedule.isBreak(at: date(2026, 3, 9, 17, 0)))

        // 10 PM to 6 AM with a break at 2 AM; the next shift is still ahead at 6 AM
        var overnight = WorkSchedule(isEnabled: true, startTimeMinutes: 22 * 60, endTimeMinutes: 6 * 60)
        overnight.breakTime = MinuteRange(startMinutes: 120, endMinutes: 180)
        XCTAssertTrue(overnight.isBreak(at: date(2026, 3, 10, 2, 30)))
        XCTAssertFalse(overnight.isBreak(at: date(2026, 3, 10, 6, 0)))
    }

    func testEndOfWorkHoursEndsOpenSessionsOnlyWhenAsked() {
        var schedule = weekdayNineToFive
        schedule.breakTime = MinuteRange(startMinutes: 720, endMinutes: 780)
        let evening = date(2026, 3, 9, 17, 0)
        let lunch = date(2026, 3, 9, 12, 0)
        func ends(_ source: SessionSource, deadline: Date? = nil, byClock: Bool = true, at now: Date) -> Bool {
            source.endsWithWorkHours(schedule, quickTimerDeadline: deadline, byClock: byClock, now: now)
        }

        XCTAssertFalse(ends(.manual, at: evening), "off by default")
        XCTAssertTrue(ends(.workSchedule(profileName: ""), at: evening))

        schedule.endsOpenSessions = true
        XCTAssertTrue(ends(.manual, at: evening))
        XCTAssertTrue(ends(.quickTimer, at: evening), "a no-limit timer has no end")
        XCTAssertFalse(ends(.manual, deadline: evening.addingTimeInterval(600), at: evening))
        XCTAssertFalse(ends(.manual, at: lunch), "a break isn't the end")
        XCTAssertFalse(ends(.manual, byClock: false, at: evening), "a schedule edit isn't the end")
        XCTAssertTrue(ends(.workSchedule(profileName: ""), byClock: false, at: lunch))
        for source in [SessionSource.until(date: evening.addingTimeInterval(600), label: nil),
                       .runningCommand(token: UUID(), now: evening), .focus, .app(name: "Zoom")] {
            XCTAssertFalse(ends(source, at: evening))
        }
    }

    func testTimeUntilHelpersFollowWindows() {
        var schedule = weekdayNineToFive
        schedule.breakTime = MinuteRange(startMinutes: 12 * 60, endMinutes: 13 * 60)
        XCTAssertEqual(schedule.timeUntilEnd(now: date(2026, 3, 9, 11, 0)), 3600)
        XCTAssertEqual(schedule.timeUntilNextStart(now: date(2026, 3, 9, 12, 30)), 1800)
        XCTAssertNil(schedule.timeUntilNextStart(now: date(2026, 3, 9, 11, 0)))
    }

    // MARK: - Overnight shifts

    /// Monday to Friday nights, 22:00-06:00
    private var nightShift: WorkSchedule {
        WorkSchedule(isEnabled: true, activeDays: [2, 3, 4, 5, 6], startTimeMinutes: 22 * 60, endTimeMinutes: 6 * 60)
    }

    func testOvernightShiftRunsPastMidnightIntoAnInactiveDay() {
        // 2026-03-09 is a Monday, 2026-03-14 a Saturday
        XCTAssertFalse(nightShift.isWithinSchedule(on: date(2026, 3, 9, 5, 0)), "Sunday night has no shift")
        XCTAssertFalse(nightShift.isWithinSchedule(on: date(2026, 3, 9, 21, 59)))
        XCTAssertTrue(nightShift.isWithinSchedule(on: date(2026, 3, 9, 22, 0)))
        XCTAssertTrue(nightShift.isWithinSchedule(on: date(2026, 3, 10, 0, 0)))
        XCTAssertTrue(nightShift.isWithinSchedule(on: date(2026, 3, 10, 5, 59)))
        XCTAssertFalse(nightShift.isWithinSchedule(on: date(2026, 3, 10, 6, 0)))
        XCTAssertTrue(nightShift.isWithinSchedule(on: date(2026, 3, 14, 5, 0)), "Friday's shift ends on Saturday")
        XCTAssertFalse(nightShift.isWithinSchedule(on: date(2026, 3, 14, 23, 0)))
    }

    func testOvernightTransitions() {
        XCTAssertEqual(nightShift.nextTransition(after: date(2026, 3, 9, 12, 0)), date(2026, 3, 9, 22, 0))
        XCTAssertEqual(nightShift.nextTransition(after: date(2026, 3, 9, 23, 0)), date(2026, 3, 10, 6, 0))
        XCTAssertEqual(nightShift.nextTransition(after: date(2026, 3, 10, 1, 0)), date(2026, 3, 10, 6, 0))
        XCTAssertEqual(nightShift.nextTransition(after: date(2026, 3, 14, 6, 0)), date(2026, 3, 16, 22, 0))
        XCTAssertEqual(nightShift.workdayEnd(on: date(2026, 3, 9, 23, 0)), date(2026, 3, 10, 6, 0))
        XCTAssertEqual(nightShift.workdayEnd(on: date(2026, 3, 10, 1, 0)), date(2026, 3, 10, 6, 0))
        XCTAssertEqual(nightShift.workdayEnd(on: date(2026, 3, 10, 7, 0)), date(2026, 3, 11, 6, 0))
    }

    func testShiftEndingAtMidnight() {
        let evening = WorkSchedule(isEnabled: true, activeDays: [2], startTimeMinutes: 16 * 60, endTimeMinutes: 0)
        XCTAssertTrue(evening.isWithinSchedule(on: date(2026, 3, 9, 23, 59)))
        XCTAssertFalse(evening.isWithinSchedule(on: date(2026, 3, 10, 0, 0)))
        XCTAssertEqual(evening.nextTransition(after: date(2026, 3, 9, 17, 0)), date(2026, 3, 10, 0, 0))
    }

    func testBreaksInAnOvernightShift() {
        var schedule = nightShift
        // After midnight
        schedule.breakTime = MinuteRange(startMinutes: 2 * 60, endMinutes: 3 * 60)
        XCTAssertTrue(schedule.isWithinSchedule(on: date(2026, 3, 10, 1, 59)))
        XCTAssertFalse(schedule.isWithinSchedule(on: date(2026, 3, 10, 2, 30)))
        XCTAssertTrue(schedule.isWithinSchedule(on: date(2026, 3, 10, 3, 0)))
        let two = date(2026, 3, 10, 2, 0).formatted(date: .omitted, time: .shortened)
        XCTAssertEqual(schedule.menuHint(now: date(2026, 3, 9, 23, 0)), "Work hours until \(two), then a break")
        let six = date(2026, 3, 10, 6, 0).formatted(date: .omitted, time: .shortened)
        XCTAssertEqual(schedule.menuHint(now: date(2026, 3, 10, 4, 0)), "Work hours until \(six)")

        // Across midnight
        schedule.breakTime = MinuteRange(startMinutes: 23 * 60 + 30, endMinutes: 30)
        XCTAssertEqual(schedule.windows(on: date(2026, 3, 9, 0, 0)), [MinuteRange(startMinutes: 1320, endMinutes: 1410),
                                                                      MinuteRange(startMinutes: 1470, endMinutes: 1800)])
        XCTAssertFalse(schedule.isWithinSchedule(on: date(2026, 3, 10, 0, 0)))
    }

    func testSkippingAfterMidnightSkipsTheShiftUnderWay() {
        var schedule = nightShift
        let now = date(2026, 3, 10, 1, 0)
        XCTAssertEqual(schedule.shiftDay(for: now), date(2026, 3, 9, 0, 0))
        schedule.setSkipped(true, on: schedule.shiftDay(for: now))
        XCTAssertFalse(schedule.isWithinSchedule(on: now))
        XCTAssertTrue(schedule.isWithinSchedule(on: date(2026, 3, 10, 22, 0)), "tonight's shift still runs")
        XCTAssertEqual(schedule.shiftDay(for: now), date(2026, 3, 9, 0, 0), "so Undo finds the same shift")
        let ten = date(2026, 3, 10, 22, 0).formatted(date: .omitted, time: .shortened)
        XCTAssertEqual(schedule.menuHint(now: now), "Skipping this shift · Work hours start today at \(ten)")

        // Pruning during the shift must not bring it back
        schedule.pruneSkippedDays(before: now)
        XCTAssertFalse(schedule.isWithinSchedule(on: now))
        schedule.pruneSkippedDays(before: date(2026, 3, 10, 6, 0))
        XCTAssertEqual(schedule.skippedDays, [])
        XCTAssertEqual(schedule.shiftDay(for: date(2026, 3, 10, 6, 0)), date(2026, 3, 10, 0, 0))
    }

    func testShiftsThatMeetCountAsOne() {
        var schedule = nightShift
        // Tuesday starts the minute Monday's night shift ends
        schedule.setHours(MinuteRange(startMinutes: 6 * 60, endMinutes: 14 * 60), forWeekday: 3)
        XCTAssertEqual(schedule.nextTransition(after: date(2026, 3, 9, 23, 0)), date(2026, 3, 10, 14, 0))
    }

    func testOvernightTransitionsAgreeWithWithinScheduleAcrossDaylightSaving() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York")!
        var schedule = WorkSchedule(isEnabled: true, activeDays: Set(1...7), startTimeMinutes: 22 * 60, endTimeMinutes: 6 * 60)
        schedule.breakTime = MinuteRange(startMinutes: 90, endMinutes: 150)
        // Clocks go forward on 8 March 2026 and back on 1 November 2026
        for (month, day) in [(3, 6), (10, 30)] {
            var moment = calendar.date(from: DateComponents(year: 2026, month: month, day: day))!
            let end = calendar.date(byAdding: .day, value: 5, to: moment)!
            while moment < end {
                guard let transition = schedule.nextTransition(after: moment, calendar: calendar) else { return XCTFail("no transition") }
                XCTAssertGreaterThan(transition, moment)
                XCTAssertEqual(schedule.isWithinSchedule(on: transition.addingTimeInterval(-1), calendar: calendar),
                               schedule.isWithinSchedule(on: moment, calendar: calendar))
                XCTAssertNotEqual(schedule.isWithinSchedule(on: transition, calendar: calendar),
                                  schedule.isWithinSchedule(on: moment, calendar: calendar))
                moment = transition
            }
        }
    }

    // MARK: - Editing a range

    func testEditingHoursKeepsTheOtherEnd() {
        let day = MinuteRange(startMinutes: 540, endMinutes: 1020)
        XCTAssertEqual(day.settingStart(22 * 60), MinuteRange(startMinutes: 1320, endMinutes: 1020))
        XCTAssertTrue(day.settingStart(22 * 60).crossesMidnight)
        XCTAssertEqual(day.settingEnd(0), MinuteRange(startMinutes: 540, endMinutes: 0))
        // The ends never meet, because an equal start and end means no hours
        XCTAssertEqual(day.settingStart(1020), MinuteRange(startMinutes: 1020, endMinutes: 1021))
        XCTAssertEqual(day.settingEnd(540), MinuteRange(startMinutes: 539, endMinutes: 540))
        XCTAssertEqual(MinuteRange(startMinutes: 0, endMinutes: 60).settingEnd(0), MinuteRange(startMinutes: 1439, endMinutes: 0))
    }

    func testEditingABreakNeverMakesItNearlyADayLong() {
        let lunch = MinuteRange(startMinutes: 720, endMinutes: 780)
        XCTAssertEqual(lunch.movingStart(to: 840), MinuteRange(startMinutes: 840, endMinutes: 900))
        XCTAssertEqual(lunch.movingStart(to: 1410), MinuteRange(startMinutes: 1410, endMinutes: 30))
        XCTAssertEqual(lunch.settingBreakEnd(800), MinuteRange(startMinutes: 720, endMinutes: 800))
        XCTAssertEqual(lunch.settingBreakEnd(660), MinuteRange(startMinutes: 659, endMinutes: 660))
        XCTAssertEqual(MinuteRange(startMinutes: 1410, endMinutes: 1430).settingBreakEnd(30),
                       MinuteRange(startMinutes: 1410, endMinutes: 30))
    }
}
