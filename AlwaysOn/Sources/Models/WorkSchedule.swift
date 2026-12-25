import Foundation

/// Represents a work schedule for automatic enable/disable
struct WorkSchedule: Codable, Equatable {
    
    // MARK: - Properties
    
    /// Whether the schedule is enabled
    var isEnabled: Bool
    
    /// Days of the week when the schedule is active (1 = Sunday, 7 = Saturday)
    var activeDays: Set<Int>
    
    /// Start time as minutes from midnight (e.g., 9:00 AM = 540)
    var startTimeMinutes: Int
    
    /// End time as minutes from midnight (e.g., 5:00 PM = 1020). Earlier than
    /// the start for an overnight shift, which ends the next day.
    var endTimeMinutes: Int

    /// Hours for particular weekdays that differ from the start and end above
    var customHours: [DayHours] = []

    /// A daily break, such as lunch, when work hours pause
    var breakTime: MinuteRange?

    /// Local dates ("yyyy-MM-dd") with no work hours: holidays, days off, Skip Today
    var skippedDays: Set<String> = []

    /// Whether the end of the day's work hours also ends sessions the user
    /// started without an end time
    var endsOpenSessions = false
    
    // MARK: - Computed Properties
    
    /// Start time as a Date (today with the scheduled time)
    var startTime: Date {
        Calendar.current.date(bySettingHour: startTimeMinutes / 60, minute: startTimeMinutes % 60, second: 0, of: Date()) ?? Date()
    }
    
    /// End time as a Date (today with the scheduled time)
    var endTime: Date {
        Calendar.current.date(bySettingHour: endTimeMinutes / 60, minute: endTimeMinutes % 60, second: 0, of: Date()) ?? Date()
    }
    
    /// Formatted start time string
    var startTimeString: String {
        return Self.timeFormatter.string(from: startTime)
    }
    
    /// Formatted end time string
    var endTimeString: String {
        return Self.timeFormatter.string(from: endTime)
    }
    
    /// Whether the current time falls within the scheduled work hours
    var isCurrentlyWithinSchedule: Bool {
        isWithinSchedule(on: Date())
    }
    
    /// Whether the given time falls within the scheduled work hours
    func isWithinSchedule(on date: Date, calendar: Calendar = .current) -> Bool {
        guard isEnabled else { return false }
        return workPeriods(around: date, calendar: calendar).contains { $0.start <= date && date < $0.end }
    }

    // MARK: - Days, Hours, and Breaks

    /// The start and end for days without their own hours
    var defaultHours: MinuteRange {
        get { MinuteRange(startMinutes: startTimeMinutes, endMinutes: endTimeMinutes) }
        set {
            startTimeMinutes = newValue.startMinutes
            endTimeMinutes = newValue.endMinutes
        }
    }

    /// Whether any active day's shift runs past midnight
    var hasOvernightHours: Bool {
        activeDays.contains { hours(forWeekday: $0).crossesMidnight }
    }

    /// Start and end minutes for a weekday: its custom hours, or the default
    func hours(forWeekday weekday: Int) -> MinuteRange {
        if let custom = customHours.first(where: { $0.weekday == weekday }) { return custom.range }
        return defaultHours
    }

    /// Whether a weekday has hours of its own
    func hasCustomHours(forWeekday weekday: Int) -> Bool {
        customHours.contains { $0.weekday == weekday }
    }

    /// Gives a weekday its own hours; nil goes back to the default hours
    mutating func setHours(_ range: MinuteRange?, forWeekday weekday: Int) {
        customHours.removeAll { $0.weekday == weekday }
        guard let range else { return }
        customHours.append(DayHours(weekday: weekday, range: range.validated))
        customHours.sort { $0.weekday < $1.weekday }
    }

    /// The work periods of the shift that starts on the day containing `date`,
    /// as minutes from that day's midnight, earliest first. An overnight shift
    /// runs past 1440. Empty on inactive or skipped days. A break splits the
    /// shift in two.
    func windows(on date: Date, calendar: Calendar = .current) -> [MinuteRange] {
        let weekday = calendar.component(.weekday, from: date)
        guard activeDays.contains(weekday), !isSkipped(date, calendar: calendar) else { return [] }
        let shift = hours(forWeekday: weekday).unwrapped
        guard shift.startMinutes < shift.endMinutes else { return [] }
        guard let pause = breakTime?.unwrapped, pause.startMinutes < pause.endMinutes else { return [shift] }
        // The break comes at the same clock time every day, so an overnight
        // shift can meet the one before or after midnight
        return [-MinuteRange.day, 0, MinuteRange.day].reduce([shift]) { windows, offset in
            let daily = MinuteRange(startMinutes: pause.startMinutes + offset, endMinutes: pause.endMinutes + offset)
            return windows.flatMap { $0.removing(daily) }
        }
    }

    /// The same work periods as moments in time. Built from calendar dates
    /// rather than fixed second offsets, so they stay correct across daylight
    /// saving changes.
    func workPeriods(startingOn date: Date, calendar: Calendar = .current) -> [DateInterval] {
        windows(on: date, calendar: calendar).compactMap { window in
            guard let start = MinuteRange.moment(window.startMinutes, on: date, calendar: calendar),
                  let end = MinuteRange.moment(window.endMinutes, on: date, calendar: calendar),
                  start < end else { return nil }
            return DateInterval(start: start, end: end)
        }
    }

    /// Work periods that can touch the day containing `date`: its own shift and
    /// the one from the day before, which may run past midnight
    private func workPeriods(around date: Date, calendar: Calendar) -> [DateInterval] {
        [-1, 0].compactMap { calendar.date(byAdding: .day, value: $0, to: calendar.startOfDay(for: date)) }
            .flatMap { workPeriods(startingOn: $0, calendar: calendar) }
    }

    /// The day whose shift `date` belongs to: yesterday until an overnight
    /// shift that began then is over, even a skipped one, and today otherwise
    func shiftDay(for date: Date, calendar: Calendar = .current) -> Date {
        let today = calendar.startOfDay(for: date)
        guard let yesterday = calendar.date(byAdding: .day, value: -1, to: today),
              isWorkday(yesterday, calendar: calendar) else { return today }
        let shift = hours(forWeekday: calendar.component(.weekday, from: yesterday))
        guard shift.crossesMidnight,
              let end = MinuteRange.moment(shift.unwrapped.endMinutes, on: yesterday, calendar: calendar),
              date < end else { return today }
        return yesterday
    }

    /// When the shift that `date` belongs to finishes (after any break), nil
    /// when that day has none. For an overnight shift that is the next morning.
    func workdayEnd(on date: Date, calendar: Calendar = .current) -> Date? {
        workPeriods(startingOn: shiftDay(for: date, calendar: calendar), calendar: calendar).last?.end
    }

    /// Whether `date` falls between two work periods of one shift
    func isBreak(at date: Date, calendar: Calendar = .current) -> Bool {
        guard isEnabled, !isWithinSchedule(on: date, calendar: calendar) else { return false }
        let periods = workPeriods(startingOn: shiftDay(for: date, calendar: calendar), calendar: calendar)
        return periods.contains { $0.end <= date } && periods.contains { $0.start > date }
    }

    // MARK: - Skipped Days

    /// The local calendar day of `date` as "yyyy-MM-dd"
    static func dayKey(for date: Date, calendar: Calendar = .current) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    func isSkipped(_ date: Date, calendar: Calendar = .current) -> Bool {
        skippedDays.contains(Self.dayKey(for: date, calendar: calendar))
    }

    mutating func setSkipped(_ skipped: Bool, on date: Date, calendar: Calendar = .current) {
        let key = Self.dayKey(for: date, calendar: calendar)
        if skipped { skippedDays.insert(key) } else { skippedDays.remove(key) }
    }

    /// Drops skipped days before the day containing `date`, so the list
    /// doesn't grow forever. A skipped overnight shift stays until it would
    /// have ended. Keys sort chronologically as strings.
    mutating func pruneSkippedDays(before date: Date, calendar: Calendar = .current) {
        let oldest = Self.dayKey(for: shiftDay(for: date, calendar: calendar), calendar: calendar)
        skippedDays = skippedDays.filter { $0 >= oldest }
    }

    /// Whether the day containing `date` would have work hours if it weren't skipped
    func isWorkday(_ date: Date, calendar: Calendar = .current) -> Bool {
        activeDays.contains(calendar.component(.weekday, from: date))
    }
    
    /// Human-readable description of active days
    var activeDaysDescription: String {
        if activeDays.isEmpty {
            return "No days selected"
        }
        
        // Check for common patterns
        if activeDays == Set([2, 3, 4, 5, 6]) {
            return "Weekdays"
        } else if activeDays == Set([1, 7]) {
            return "Weekends"
        } else if activeDays == Set(1...7) {
            return "Every day"
        }
        
        let sortedDays = activeDays.sorted()
        let dayNames = sortedDays.map { dayName(for: $0) }
        return dayNames.joined(separator: ", ")
    }
    
    // MARK: - Initialization
    
    init(isEnabled: Bool = false, activeDays: Set<Int> = [2, 3, 4, 5, 6], startTimeMinutes: Int = 540, endTimeMinutes: Int = 1020) {
        self.isEnabled = isEnabled
        self.activeDays = activeDays
        let hours = MinuteRange(startMinutes: startTimeMinutes, endMinutes: endTimeMinutes).validated
        self.startTimeMinutes = hours.startMinutes
        self.endTimeMinutes = hours.endMinutes
    }
    
    // MARK: - Static Defaults
    
    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.timeStyle = .short
        return formatter
    }()
    
    /// Default work schedule: Monday-Friday, 9 AM - 5 PM
    static let `default` = WorkSchedule(
        isEnabled: false,
        activeDays: [2, 3, 4, 5, 6], // Mon-Fri
        startTimeMinutes: 9 * 60,     // 9:00 AM
        endTimeMinutes: 17 * 60       // 5:00 PM
    )
    
    // MARK: - Helper Methods
    
    /// Get the short name for a weekday
    private func dayName(for weekday: Int) -> String {
        let symbols = Self.shortWeekdaySymbols
        return symbols[(weekday - 1) % 7]
    }
    
    /// Check if a specific day is active
    func isDayActive(_ weekday: Int) -> Bool {
        activeDays.contains(weekday)
    }
    
    /// Toggle a specific day
    mutating func toggleDay(_ weekday: Int) {
        if activeDays.contains(weekday) {
            activeDays.remove(weekday)
        } else {
            activeDays.insert(weekday)
        }
    }
    
    private static let shortWeekdaySymbols: [String] = {
        let formatter = DateFormatter()
        formatter.locale = Locale.current
        return formatter.shortWeekdaySymbols ?? ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
    }()
    
    /// The next moment after `date` when the schedule starts or ends, nil when it never changes.
    /// Shifts that touch or overlap count as one, so nothing changes between them.
    func nextTransition(after date: Date, calendar: Calendar = .current) -> Date? {
        guard isEnabled, !activeDays.isEmpty else { return nil }
        let today = calendar.startOfDay(for: date)
        // Look far enough ahead to clear a long run of skipped days
        for dayOffset in 0...Self.transitionSearchDays {
            guard let day = calendar.date(byAdding: .day, value: dayOffset, to: today) else { continue }
            let change = workPeriods(around: day, calendar: calendar)
                .flatMap { [$0.start, $0.end] }
                .filter { $0 > date && calendar.isDate($0, inSameDayAs: day) }
                .sorted()
                .first {
                    isWithinSchedule(on: $0, calendar: calendar)
                        != isWithinSchedule(on: $0.addingTimeInterval(-1), calendar: calendar)
                }
            if let change { return change }
        }
        return nil
    }

    /// How many days ahead nextTransition looks
    static let transitionSearchDays = 400

    /// One line for the menu: when work hours end, or when they next start
    func menuHint(now: Date, calendar: Calendar = .current) -> String? {
        guard let next = nextTransition(after: now, calendar: calendar) else { return nil }
        let time = next.formatted(date: .omitted, time: .shortened)
        if isWithinSchedule(on: now, calendar: calendar) {
            let hasBreakAhead = workdayEnd(on: now, calendar: calendar).map { next < $0 } ?? false
            return hasBreakAhead ? "Work hours until \(time), then a break" : "Work hours until \(time)"
        }
        let day: String
        if calendar.isDate(next, inSameDayAs: now) {
            day = "today"
        } else if let tomorrow = calendar.date(byAdding: .day, value: 1, to: now),
                  calendar.isDate(next, inSameDayAs: tomorrow) {
            day = "tomorrow"
        } else {
            day = next.formatted(.dateTime.weekday(.wide))
        }
        let shiftDay = shiftDay(for: now, calendar: calendar)
        let isSkipping = isSkipped(shiftDay, calendar: calendar) && isWorkday(shiftDay, calendar: calendar)
        let skipped = calendar.isDate(shiftDay, inSameDayAs: now) ? "Skipping today · " : "Skipping this shift · "
        return (isSkipping ? skipped : "") + "Work hours start \(day) at \(time)"
    }

    /// Time until work hours next start, nil while within them or when they never start
    func timeUntilNextStart(now: Date = Date()) -> TimeInterval? {
        guard isEnabled, !isWithinSchedule(on: now), let next = nextTransition(after: now) else { return nil }
        return next.timeIntervalSince(now)
    }

    /// Time until the current work period ends (a break or the end of the day)
    func timeUntilEnd(now: Date = Date()) -> TimeInterval? {
        guard isWithinSchedule(on: now), let next = nextTransition(after: now) else { return nil }
        return next.timeIntervalSince(now)
    }
}

// MARK: - Hours Types

/// A span of the day in minutes from midnight, start inclusive, end exclusive.
/// An end before the start is on the next day.
struct MinuteRange: Codable, Equatable {
    /// Minutes in a day
    static let day = 24 * 60

    var startMinutes: Int
    var endMinutes: Int

    var crossesMidnight: Bool { endMinutes < startMinutes }

    /// The same span with an end on the next day counted past 1440, so the
    /// end always follows the start
    var unwrapped: MinuteRange {
        MinuteRange(startMinutes: startMinutes, endMinutes: crossesMidnight ? endMinutes + Self.day : endMinutes)
    }

    /// How many minutes the span lasts
    var length: Int { unwrapped.endMinutes - startMinutes }

    /// Both ends clamped into the day, and never equal
    var validated: MinuteRange {
        let start = max(0, min(startMinutes, Self.day - 1))
        let end = max(0, min(endMinutes, Self.day - 1))
        guard start == end else { return MinuteRange(startMinutes: start, endMinutes: end) }
        let earlier = min(start, Self.day - 2)
        return MinuteRange(startMinutes: earlier, endMinutes: earlier + 1)
    }

    /// What is left of this span without `other`. Both must be unwrapped.
    func removing(_ other: MinuteRange) -> [MinuteRange] {
        guard other.startMinutes < endMinutes, other.endMinutes > startMinutes else { return [self] }
        return [MinuteRange(startMinutes: startMinutes, endMinutes: other.startMinutes),
                MinuteRange(startMinutes: other.endMinutes, endMinutes: endMinutes)]
            .filter { $0.startMinutes < $0.endMinutes }
    }

    // MARK: Editing

    /// A new start with the end left alone; an end before it is the next day
    func settingStart(_ minutes: Int) -> MinuteRange {
        MinuteRange(startMinutes: minutes, endMinutes: endMinutes == minutes ? (minutes + 1) % Self.day : endMinutes)
    }

    /// A new end with the start left alone; an end before it is the next day
    func settingEnd(_ minutes: Int) -> MinuteRange {
        MinuteRange(startMinutes: startMinutes == minutes ? (minutes + Self.day - 1) % Self.day : startMinutes, endMinutes: minutes)
    }

    /// Moves the whole span to a new start, keeping its length
    func movingStart(to minutes: Int) -> MinuteRange {
        MinuteRange(startMinutes: minutes, endMinutes: (minutes + length) % Self.day)
    }

    /// A new end for a break. An end just before the start means a shorter
    /// break was wanted, not one of nearly a day, so the start gives way.
    func settingBreakEnd(_ minutes: Int) -> MinuteRange {
        let changed = settingEnd(minutes)
        guard changed.length > Self.day / 2 else { return changed }
        return MinuteRange(startMinutes: (minutes + Self.day - 1) % Self.day, endMinutes: minutes)
    }

    // MARK: Times

    /// The moment `minutes` after midnight by the clock on the day containing
    /// `date`; 1440 and up is the next day
    static func moment(_ minutes: Int, on date: Date, calendar: Calendar = .current) -> Date? {
        guard let target = calendar.date(byAdding: .day, value: minutes / day, to: calendar.startOfDay(for: date)) else { return nil }
        let clock = minutes % day
        return calendar.date(bySettingHour: clock / 60, minute: clock % 60, second: 0, of: target)
    }

    /// "12:00 PM – 1:00 PM"
    var formatted: String {
        "\(Self.format(startMinutes)) – \(Self.format(endMinutes))"
    }

    static func format(_ minutes: Int) -> String {
        (moment(minutes, on: Date()) ?? Date()).formatted(date: .omitted, time: .shortened)
    }
}

/// Hours for one weekday that differ from the schedule's default
struct DayHours: Codable, Equatable, Identifiable {
    /// 1 = Sunday ... 7 = Saturday
    var weekday: Int
    var range: MinuteRange

    var id: Int { weekday }
}

extension WorkSchedule {
    private enum CodingKeys: String, CodingKey {
        case isEnabled, activeDays, startTimeMinutes, endTimeMinutes, customHours, breakTime, skippedDays,
             endsOpenSessions
    }

    /// Schedules saved before a field existed get its default
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        isEnabled = try container.decode(Bool.self, forKey: .isEnabled)
        activeDays = try container.decode(Set<Int>.self, forKey: .activeDays)
        startTimeMinutes = try container.decode(Int.self, forKey: .startTimeMinutes)
        endTimeMinutes = try container.decode(Int.self, forKey: .endTimeMinutes)
        customHours = try container.decodeIfPresent([DayHours].self, forKey: .customHours) ?? []
        breakTime = try container.decodeIfPresent(MinuteRange.self, forKey: .breakTime)
        skippedDays = try container.decodeIfPresent(Set<String>.self, forKey: .skippedDays) ?? []
        endsOpenSessions = try container.decodeIfPresent(Bool.self, forKey: .endsOpenSessions) ?? false
    }
}

// MARK: - Day of Week Helper

enum DayOfWeek: Int, CaseIterable, Identifiable {
    case sunday = 1
    case monday = 2
    case tuesday = 3
    case wednesday = 4
    case thursday = 5
    case friday = 6
    case saturday = 7
    
    var id: Int { rawValue }
    
    var shortName: String {
        let symbols = Self.shortSymbols
        return symbols[(rawValue - 1) % 7]
    }
    
    var name: String {
        let symbols = Self.fullSymbols
        return symbols[(rawValue - 1) % 7]
    }
    
    private static let shortSymbols: [String] = {
        let formatter = DateFormatter()
        formatter.locale = Locale.current
        return formatter.shortWeekdaySymbols ?? ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
    }()
    
    private static let fullSymbols: [String] = {
        let formatter = DateFormatter()
        formatter.locale = Locale.current
        return formatter.weekdaySymbols ?? ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]
    }()
    
    /// Returns weekdays in the order starting from Monday (more common for work schedules)
    static var workWeekOrder: [DayOfWeek] {
        [.monday, .tuesday, .wednesday, .thursday, .friday, .saturday, .sunday]
    }
}
