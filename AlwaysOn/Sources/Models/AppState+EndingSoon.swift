import Combine
import Foundation

/// Warns a few minutes before a session reaches its end time, with a button
/// to add time
extension AppState {
    func setupEndingSoonWarning() {
        notificationManager.onAddTimeTapped = { [weak self] in self?.addTimeFromWarning() }
        Publishers.CombineLatest3($isActive, $quickTimerEndTime, $sessionSource)
            .debounce(for: .zero, scheduler: DispatchQueue.main)
            .sink { [weak self] _ in self?.planEndingSoonWarning() }
            .store(in: &cancellables)
    }

    /// Plans one warning per end time. Moving the end plans a new one, and
    /// takes back a warning that no longer holds.
    private func planEndingSoonWarning() {
        let deadline = EndingSoon.deadline(source: sessionSource, quickTimerDeadline: quickTimerEndTime, isActive: isActive)
        guard deadline != endingSoonDeadline else { return }
        endingSoonDeadline = deadline
        notificationManager.withdrawEndingSoon()
        scheduleEndingSoonTimer()
    }

    private func scheduleEndingSoonTimer() {
        endingSoonTimer?.invalidate()
        endingSoonTimer = nil
        guard let deadline = endingSoonDeadline,
              let fireDate = EndingSoon.warningDate(for: deadline, now: Date()) else { return }
        let timer = Timer(fire: fireDate, interval: 0, repeats: false) { [weak self] _ in
            Task { @MainActor in self?.warnIfEndingSoon() }
        }
        timer.tolerance = 1
        RunLoop.main.add(timer, forMode: .common)
        endingSoonTimer = timer
    }

    /// Timers don't fire while the Mac sleeps and don't follow clock changes,
    /// so give an overdue warning now and set the timer again for a later one
    func recheckEndingSoonWarning() {
        guard endingSoonTimer != nil, let deadline = endingSoonDeadline else { return }
        if EndingSoon.warningDate(for: deadline, now: Date()) == nil {
            warnIfEndingSoon()
        } else {
            scheduleEndingSoonTimer()
        }
    }

    private func warnIfEndingSoon() {
        // No timer means this end time's warning was already given or dropped
        guard endingSoonTimer != nil, let deadline = endingSoonDeadline else { return }
        endingSoonTimer?.invalidate()
        endingSoonTimer = nil
        let now = Date()
        guard isActive, sessionDeadline == deadline, deadline > now else { return }
        notificationManager.notifyEndingSoon(message: EndingSoon.message(deadline: deadline, now: now))
    }

    private func addTimeFromWarning() {
        if hasActiveOrPausedSession {
            addTime(TimeInterval(EndingSoon.addedMinutes * 60))
        } else {
            // The session ended just before the click
            startWithQuickTimer(.custom(minutes: EndingSoon.addedMinutes))
        }
    }
}
