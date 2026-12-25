import Foundation

/// Codable case names retain the persisted format of existing sessions.
enum SessionSource: Codable, Equatable {
    case manual
    case workSchedule(profileName: String)
    case quickTimer
    case until(date: Date, label: String?)
    case command(token: UUID, deadline: Date)
    /// Started by a Focus filter; ends when the Focus turns off
    case focus
    /// Started when an app opened; ends when the chosen apps have all quit
    case app(name: String)

    static func validatedUntil(date: Date, label: String? = nil, now: Date, hasPermission: Bool) -> SessionSource? {
        guard hasPermission, date.timeIntervalSinceReferenceDate.isFinite, date > now else { return nil }
        return .until(date: date, label: label)
    }

    static func runningCommand(token: UUID, now: Date) -> SessionSource {
        .command(token: token, deadline: now.addingTimeInterval(24 * 60 * 60))
    }

    func endCondition(quickTimerDeadline: Date?) -> SessionEndCondition {
        switch self {
        case .until(let date, _): return .deadline(date)
        case .command(let token, let deadline): return .command(token: token, deadline: deadline)
        case .manual, .quickTimer, .workSchedule, .focus, .app:
            return quickTimerDeadline.map { .deadline($0) } ?? .unlimited
        }
    }

    func canRestore(isActive: Bool = true, quickTimerDeadline: Date?, now: Date) -> Bool {
        if case .command = self { return false }
        // The Focus may have ended while AlwaysOn wasn't running to hear it
        if case .focus = self { return false }
        // The app may have quit; AlwaysOn starts again at launch if it is open
        if case .app = self { return false }
        guard isActive || chosenEndDate != nil else { return false }
        // A missing timer deadline is legitimate for a no-limit quick timer.
        return !endCondition(quickTimerDeadline: quickTimerDeadline).hasExpired(at: now)
    }

    /// The absolute end the user or command chose; nil for sources whose end is a quick timer.
    var chosenEndDate: Date? {
        switch self {
        case .until(let date, _), .command(_, let date): return date
        case .manual, .quickTimer, .workSchedule, .focus, .app: return nil
        }
    }

    /// The source after the user cancels the countdown. Until and command sessions carry
    /// their own deadline, so they become manual; other sources keep their owner
    /// (a schedule-started session must still stop when the schedule ends).
    var cancellingCountdown: SessionSource {
        chosenEndDate == nil ? self : .manual
    }

    /// The source and deadline after adding `seconds`. A session with an end
    /// moves that end later (from now, if it already passed); an unlimited one
    /// gains an end `seconds` from now. A command session becomes an Until
    /// session, because the user has taken it over.
    func addingTime(_ seconds: TimeInterval, quickTimerDeadline: Date?, now: Date) -> (source: SessionSource, deadline: Date) {
        let current = endCondition(quickTimerDeadline: quickTimerDeadline).deadline
        let deadline = max(current ?? now, now).addingTimeInterval(seconds)
        switch self {
        case .until(_, let label): return (.until(date: deadline, label: label), deadline)
        case .command: return (.until(date: deadline, label: nil), deadline)
        case .manual, .quickTimer, .workSchedule, .focus, .app: return (self, deadline)
        }
    }

    /// Whether the end of work hours ends this session. Sessions that work
    /// hours started always end. Ones the user started without an end time end
    /// only when the schedule says so, and then only once the clock passes the
    /// end of the day's hours: not at a break, and not on a schedule edit.
    func endsWithWorkHours(_ schedule: WorkSchedule, quickTimerDeadline: Date?, byClock: Bool, now: Date,
                           calendar: Calendar = .current) -> Bool {
        switch self {
        case .workSchedule: return true
        case .manual, .quickTimer:
            return schedule.endsOpenSessions && byClock && quickTimerDeadline == nil
                && !schedule.isBreak(at: now, calendar: calendar)
        case .until, .command, .focus, .app: return false
        }
    }

    var relinquishingCommand: SessionSource {
        guard case .command(_, let deadline) = self else { return self }
        return .until(date: deadline, label: nil)
    }
}

enum SessionEndCondition: Equatable {
    case unlimited
    case deadline(Date)
    case command(token: UUID, deadline: Date)

    var deadline: Date? {
        switch self {
        case .unlimited: return nil
        case .deadline(let date), .command(_, let date): return date
        }
    }

    func hasExpired(at now: Date) -> Bool {
        guard let deadline else { return false }
        return !deadline.timeIntervalSinceReferenceDate.isFinite || deadline <= now
    }

    func matchesFinish(token: UUID) -> Bool {
        guard case .command(let owner, _) = self else { return false }
        return owner == token
    }
}

/// The warning shortly before a session reaches its end time
enum EndingSoon {
    /// How long before the end the warning comes
    static let lead: TimeInterval = 5 * 60
    /// What the warning's button adds
    static let addedMinutes = 30

    /// The end time worth a warning: only a running session's. A command's end
    /// is a safety limit, not a time anyone chose.
    static func deadline(source: SessionSource?, quickTimerDeadline: Date?, isActive: Bool) -> Date? {
        guard isActive else { return nil }
        if case .command? = source { return nil }
        return (source ?? .manual).endCondition(quickTimerDeadline: quickTimerDeadline).deadline
    }

    /// When to warn about `deadline`; nil when it is already closer than the
    /// lead, because whoever just chose that end knows about it
    static func warningDate(for deadline: Date, now: Date) -> Date? {
        let date = deadline.addingTimeInterval(-lead)
        return date > now ? date : nil
    }

    static func message(deadline: Date, now: Date) -> String {
        let minutes = max(1, Int((deadline.timeIntervalSince(now) / 60).rounded()))
        return "It ends in \(minutes) \(minutes == 1 ? "minute" : "minutes"), at \(deadline.formatted(date: .omitted, time: .shortened))."
    }
}
