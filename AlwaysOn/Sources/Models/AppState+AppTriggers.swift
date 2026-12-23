import Foundation

/// Starts a session when a chosen app opens, and ends it when the last of
/// them quits
extension AppState {
    private var isAppSession: Bool {
        if case .app? = sessionSource { return true }
        return false
    }

    private var runningTriggerApps: Set<String> {
        startsWithApps ? runningAppMonitor.running(of: triggerApps) : []
    }

    /// Watches launches and quits only while a setting needs them
    func updateRunningAppMonitoring() {
        runningAppMonitor.setEnabled(requireTargetApp || startsWithApps)
    }

    /// An app opened or quit
    func handleRunningAppsChange() {
        switch appTriggers.update(running: runningTriggerApps) {
        case .opened(let bundleID)?: startAppSession(bundleID)
        case .allQuit?: endAppSession()
        case nil: break
        }
    }

    /// The switch or the list of apps changed. Choosing an app that is already
    /// open starts a session; leaving none chosen ends the one they started.
    func handleTriggerSettingsChange() {
        updateRunningAppMonitoring()
        let event = appTriggers.update(running: runningTriggerApps)
        // Switching profiles never starts a session
        guard !isApplyingProfile else { return }
        switch event {
        case .opened(let bundleID)?: startAppSession(bundleID)
        case .allQuit?: if isAppSession { stopSession() }
        case nil: break
        }
    }

    /// Starts a session if a chosen app is already open: at launch, and after
    /// joining a Wi-Fi network switched the profile
    func startForOpenTriggerApp() {
        let running = runningTriggerApps
        _ = appTriggers.update(running: running)
        if let bundleID = running.sorted().first { startAppSession(bundleID) }
    }

    private func triggerAppName(_ bundleID: String) -> String? {
        (TargetApp.catalog + customTargetApps).first { $0.bundleID == bundleID }?.name
    }

    private func startAppSession(_ bundleID: String) {
        // Like work hours, never replaces a session, even a paused one
        guard !hasActiveOrPausedSession else { return }
        accessibilityPermission.refresh()
        guard hasAccessibilityPermission else { return }
        let name = triggerAppName(bundleID) ?? "an app"
        stopSession()
        sessionSource = .app(name: name)
        isActive = true
        notificationManager.notifyAppSessionStarted(appName: name)
    }

    private func endAppSession() {
        guard isAppSession, hasActiveOrPausedSession else { return }
        let wasActive = isActive
        let onlyApp = triggerApps.count == 1 ? triggerApps.first.flatMap(triggerAppName) : nil
        stopSession()
        let event = AutoStopEvent(reason: .appsQuit(onlyApp: onlyApp), date: Date())
        lastAutoStop = event
        // Work hours didn't start their own session while this one ran, so
        // they take over now, unless the user had paused
        if wasActive, workScheduleManager.isWithinSchedule {
            handleWorkScheduleChange(isWithinSchedule: true)
        }
        if !isActive { notificationManager.notifyAppSessionEnded(message: event.message) }
    }
}
