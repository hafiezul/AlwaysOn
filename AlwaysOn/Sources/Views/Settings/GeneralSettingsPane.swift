import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// General settings pane with launch at login, activity interval, activity method, and permission status
struct GeneralSettingsPane: View {
    @EnvironmentObject var appState: AppState
    @State private var launchAtLogin = LaunchAtLoginManager.isEnabled
    
    @State private var cliInstallation = CLIInstallation()
    @State private var cliStatus: CLIInstallation.Status = .absent
    @State private var cliVersion: String?
    @State private var cliCanUninstall = false
    @State private var cliError: String?

    // Activity interval options in seconds
    private let intervalOptions: [(label: String, value: TimeInterval)] = [
        ("30 seconds", 30),
        ("45 seconds (Default)", 45),
        ("1 minute", 60),
        ("2 minutes", 120),
        ("5 minutes", 300)
    ]

    /// Preset tag matching the current interval, nil when it is a custom value
    private var intervalPickerSelection: Binding<TimeInterval?> {
        Binding(
            get: { intervalOptions.first { $0.value == appState.activityInterval }?.value },
            set: { if let value = $0 { appState.activityInterval = value } }
        )
    }

    /// Editing surface for the custom interval, clamped on commit
    private var customIntervalSeconds: Binding<Int> {
        Binding(
            get: { Int(appState.activityInterval) },
            set: { appState.activityInterval = TimeInterval(min(max($0, 10), 3600)) }
        )
    }

    /// Preset tag matching the current auto-disable duration, nil when custom
    private var timerPickerSelection: Binding<QuickTimerDuration?> {
        Binding(
            get: { QuickTimerDuration.allCases.first { $0 == appState.defaultTimerDuration } },
            set: { if let duration = $0 { appState.defaultTimerDuration = duration } }
        )
    }

    /// Editing surface for the custom duration in minutes, clamped on commit
    private var customTimerMinutes: Binding<Int> {
        Binding(
            get: {
                if case .custom(let minutes) = appState.defaultTimerDuration { return minutes }
                return Int((appState.defaultTimerDuration.seconds ?? 0) / 60)
            },
            set: {
                let clamped = min(max($0, QuickTimerDuration.customMinutesRange.lowerBound),
                                  QuickTimerDuration.customMinutesRange.upperBound)
                appState.defaultTimerDuration = .custom(minutes: clamped)
            }
        )
    }
    
    private var energyCaption: String {
        let effect = "a fixed interval doubles, up to 2 minutes, and wake-ups get more slack."
        guard let reason = appState.energyState.summary else {
            return "When Low Power Mode is on or the Mac runs hot, " + effect
        }
        return appState.savesEnergyWhenConstrained ? "\(reason), so " + effect : "\(reason)."
    }

    private var notificationsEnabledBinding: Binding<Bool> {
        Binding(
            get: { appState.notificationManager.isEnabled },
            set: { appState.notificationManager.isEnabled = $0 }
        )
    }

    var body: some View {
        Form {
            // Startup section
            Section {
                Toggle("Launch at Login", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { newValue in
                        LaunchAtLoginManager.isEnabled = newValue
                    }
            } header: {
                Text("Startup")
            }
            

            // Activity section
            Section {
                Picker("Pacing", selection: $appState.pulsePacing) {
                    ForEach(PulsePacing.allCases) { pacing in
                        Text(pacing.title).tag(pacing)
                    }
                }
                .pickerStyle(.segmented)

                if appState.pulsePacing == .fixed {
                    Picker("Activity Interval", selection: intervalPickerSelection) {
                        ForEach(intervalOptions, id: \.value) { option in
                            Text(option.label).tag(option.value as TimeInterval?)
                        }
                        Text("Custom…").tag(nil as TimeInterval?)
                    }
                    .pickerStyle(.menu)

                    if intervalPickerSelection.wrappedValue == nil {
                        HStack {
                            Text("Seconds")
                            Spacer()
                            TextField(value: customIntervalSeconds, format: .number.grouping(.never)) {
                                Text("10-3600")
                            }
                            .frame(width: 80)
                            .multilineTextAlignment(.trailing)
                        }
                    }
                } else {
                    Picker("Send input after idle for", selection: $appState.adaptivePostAfter) {
                        ForEach(AdaptivePostAfter.allCases) { option in
                            Text(option.title).tag(option)
                        }
                    }
                    .pickerStyle(.menu)
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text(appState.pulsePacing == .fixed
                         ? "Simulates activity on a fixed interval, whether or not you're using the Mac."
                         : "Sends no input while you're working and wakes only when input is due, so it uses far less energy. Keeps the display awake during a session, as the fixed interval does.")
                    Text(appState.pacingStatus)
                }
                .font(.caption)
                .foregroundColor(.secondary)
                
                Picker("Activity Method", selection: $appState.activityMethod) {
                    ForEach(ActivityMethod.allCases) { method in
                        Label(method.title, systemImage: method.systemImage)
                            .tag(method)
                    }
                }
                .pickerStyle(.menu)
                
                Text(appState.activityMethod.description)
                    .font(.caption)
                    .foregroundColor(.secondary)
                
                Picker("Auto-disable after", selection: timerPickerSelection) {
                    ForEach(QuickTimerDuration.allCases) { duration in
                        Text(duration.title).tag(duration as QuickTimerDuration?)
                    }
                    Text("Custom…").tag(nil as QuickTimerDuration?)
                }
                .pickerStyle(.menu)

                if timerPickerSelection.wrappedValue == nil {
                    HStack {
                        Text("Minutes")
                        Spacer()
                        TextField(value: customTimerMinutes, format: .number.grouping(.never)) {
                            Text("1-1440")
                        }
                        .frame(width: 80)
                        .multilineTextAlignment(.trailing)
                    }
                }
                
                Text("Automatically pause after the selected duration. Choose 'No limit' to stay active indefinitely.")
                    .font(.caption)
                    .foregroundColor(.secondary)

                Toggle("Only simulate when idle", isOn: $appState.simulateOnlyWhenIdle)
                    .disabled(appState.pulsePacing == .adaptive)

                Text(appState.pulsePacing == .adaptive
                     ? "Adaptive pacing already waits until you're idle."
                     : "Skips simulated input whenever you produced input in the last 30 seconds, since your own activity already keeps the system awake.")
                    .font(.caption)
                    .foregroundColor(.secondary)

                Toggle("Pause while screen is locked", isOn: $appState.pauseWhileScreenLocked)

                Text("Most chat apps show you as Away on a locked Mac anyway, and simulated input would keep waking the display. Simulation always pauses while the Mac sleeps or another user is switched in, and resumes on its own.")
                    .font(.caption)
                    .foregroundColor(.secondary)

                Toggle("Global hotkey", isOn: $appState.globalHotKeyEnabled)

                if appState.globalHotKeyEnabled {
                    HStack(alignment: .firstTextBaseline) {
                        Text("Shortcut")
                        Spacer()
                        HotKeyRecorder()
                    }
                    if appState.isHotKeyUnavailable {
                        Label("Another app is using \(appState.globalHotKey.displayString). Record a different shortcut.",
                              systemImage: "exclamationmark.triangle.fill")
                            .font(.caption)
                            .foregroundColor(.orange)
                    }
                }

                Text("Toggles your session from any app, even with the menu closed. Click the shortcut to record a new one.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            } header: {
                Text("Activity")
            }
            
            // Power section
            Section {
                Picker("Prevent sleep", selection: $appState.sleepPrevention) {
                    ForEach(SleepPrevention.allCases) { option in
                        Text(option.title).tag(option)
                    }
                }
                .pickerStyle(.menu)

                Text("Keeps the Mac awake during a session even when no input is sent, for example while no target app is running or a long command runs. While the screen is locked, only the Mac stays awake. Closing the lid still sleeps the Mac.")
                    .font(.caption)
                    .foregroundColor(.secondary)

                Picker("Dim display when I'm away for", selection: $appState.dimAfter) {
                    ForEach(DimAfter.allCases) { option in
                        Text(option.title).tag(option)
                    }
                }
                .pickerStyle(.menu)

                Text("Slowly fades the built-in display to dark during a session once you haven't touched the keyboard or mouse for this long, and fades it back at your first input. The session keeps running. If you change the brightness yourself, your setting stays. AlwaysOn doesn't dim while another app keeps the display on, such as during a video. External displays don't dim.")
                    .font(.caption)
                    .foregroundColor(.secondary)

                if appState.dimAfter != .never {
                    Toggle("Pulse the keyboard light while dimmed", isOn: $appState.glowsWhileDimmed)

                    Text("A slow glow shows that the Mac is on, not switched off. Your keyboard light goes back to its own level when you return. If you keep it off, it stays off.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }

                Toggle("Save energy in Low Power Mode or when hot", isOn: $appState.savesEnergyWhenConstrained)

                Text(energyCaption)
                    .font(.caption)
                    .foregroundColor(.secondary)
            } header: {
                Text("Power")
            }

            // Safety section
            Section {
                Picker("Stop after I'm away for", selection: $appState.awayLimit) {
                    ForEach(AwayLimit.allCases) { limit in
                        Text(limit.title).tag(limit)
                    }
                }
                .pickerStyle(.menu)

                Text("Ends a session once you haven't touched the keyboard or mouse for this long, so a forgotten session doesn't run overnight. AlwaysOn's own input doesn't count.")
                    .font(.caption)
                    .foregroundColor(.secondary)

                Picker("Stop on low battery", selection: $appState.batteryStopThreshold) {
                    ForEach(BatteryStopThreshold.allCases) { threshold in
                        Text(threshold.title).tag(threshold)
                    }
                }
                .pickerStyle(.menu)

                Text("Ends a session when the battery reaches this level while unplugged. Has no effect on Macs without a battery.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            } header: {
                Text("Safety")
            }

            // Target app section
            Section {
                Toggle("Only while a target app is running", isOn: $appState.requireTargetApp)

                if appState.requireTargetApp {
                    AppChecklist(apps: TargetApp.catalog + appState.customTargetApps, selection: $appState.targetApps) { url in
                        appState.addTargetApp(at: url) ? nil : "AlwaysOn couldn't use that app. Choose another."
                    }
                }

                Text("Skips simulated input while none of the selected apps are running. The session stays active and resumes simulating as soon as one starts. Use Add App… for an app that isn't listed.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            } header: {
                Text("Target Apps")
            }

            // App trigger section
            Section {
                Toggle("Start when an app opens", isOn: $appState.startsWithApps)

                if appState.startsWithApps {
                    AppChecklist(apps: TargetApp.catalog + appState.customTargetApps.filter(TargetApp.reportsLaunch),
                                 selection: $appState.triggerApps) { appState.addTriggerApp(at: $0) }
                }

                Text("Starts a session when a selected app opens and ends it when the last of them quits. Closing an app's window doesn't quit it. A session you started another way is left alone.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            } header: {
                Text("Start with Apps")
            }
            
            // Menu bar section
            Section {
                Picker("Show in menu bar", selection: $appState.menuBarLabelStyle) {
                    ForEach(MenuBarLabelStyle.allCases) { style in
                        Text(style.title).tag(style)
                    }
                }
                .pickerStyle(.menu)

                Text("Time left appears next to the icon while a timed session runs: minutes, then seconds in the last minute.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            } header: {
                Text("Menu Bar")
            }

            // Notifications section
            Section {
                Toggle("Show notifications", isOn: notificationsEnabledBinding)

                if appState.notificationManager.authorizationStatus == .denied {
                    HStack {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundColor(.orange)
                        Text("Notifications are turned off for AlwaysOn in System Settings.")
                            .font(.caption)
                            .foregroundColor(.secondary)
                        Spacer()
                        Button("Open Settings") {
                            appState.notificationManager.openNotificationSettings()
                        }
                        .font(.caption)
                    }
                }

                Text("Warns you 5 minutes before a session reaches its end time, with a button to add 30 minutes. Also tells you when work hours or an app start or end a session, when a timer ends during work hours, and when a safety stop ends a session.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            } header: {
                Text("Notifications")
            }

            commandLineToolSection

            UsageStatisticsSection(telemetry: appState.telemetry)

            // Permission status section
            Section {
                ForEach(PermissionRowModel.all(appState: appState,
                                               calendarAccess: CalendarEventProvider.currentAccessState(),
                                               requestCalendar: { appState.showPermissionsWindow() })) { row in
                    PermissionRow(model: row, compact: true)
                }

                HStack {
                    Text("Only Accessibility is required. The others turn on optional features.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Spacer()
                    Button("Open Setup…") { appState.showPermissionsWindow() }
                }
            } header: {
                Text("Permissions")
            }
        }
        .formStyle(.grouped)
        .onAppear {
            launchAtLogin = LaunchAtLoginManager.isEnabled
            refreshCLIInstallation()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            refreshCLIInstallation()
        }
    }
    
    private var commandLineToolSection: some View {
        Section {
            Text(cliStatusDescription)
                .textSelection(.enabled)
            LabeledContent("Bundled Version / Build", value: cliVersion ?? "Unavailable")
            LabeledContent("Command Path") {
                Text(cliInstallation.linkURL.path)
                    .textSelection(.enabled)
            }
            Text("The CLI ships with this app and updates with it.")
                .font(.caption)
                .foregroundColor(.secondary)

            HStack {
                switch cliStatus {
                case .absent:
                    Button("Install") { performCLIAction { try cliInstallation.install() } }
                case .current:
                    Button("Uninstall") { performCLIAction { try cliInstallation.uninstall() } }
                case .anotherApp:
                    Button("Use This App") { performCLIAction { try cliInstallation.install() } }
                case .brokenOwnedLink:
                    Button("Repair") { performCLIAction { try cliInstallation.install() } }
                    Button("Uninstall") { performCLIAction { try cliInstallation.uninstall() } }
                        .disabled(!cliCanUninstall)
                case .missingBundledCLI:
                    Button("Install") {}.disabled(true)
                    Button("Uninstall") { performCLIAction { try cliInstallation.uninstall() } }
                        .disabled(!cliCanUninstall)
                case .conflict:
                    Button("Install") {}.disabled(true)
                    Button("Uninstall") {}.disabled(true)
                }
            }

            if let cliError {
                Text(cliError)
                    .foregroundColor(.red)
                    .textSelection(.enabled)
                    .accessibilityLabel("Command line tool error: \(cliError)")
            }

            Text("Uses ~/.local/bin. Your shell may need PATH configuration.")
                .font(.caption)
                .foregroundColor(.secondary)
            Button("Copy PATH Command") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(#"export PATH="$HOME/.local/bin:$PATH""#, forType: .string)
            }
        } header: {
            Text("Command Line Tool")
        }
    }

    private var cliStatusDescription: String {
        switch cliStatus {
        case .absent:
            return "Not installed."
        case .current:
            return "Installed for this app."
        case .anotherApp(let appURL):
            return "Installed for a different copy at \(appURL.path). Use This App to replace that link."
        case .brokenOwnedLink:
            return "This app's command link is broken. Repair it or uninstall it."
        case .missingBundledCLI:
            return "Command line tool unavailable. Reinstall the full AlwaysOn app to restore the bundled CLI."
        case .conflict:
            return "Another file or command exists at this path. AlwaysOn will preserve it. Installation and removal are disabled."
        }
    }

    private func refreshCLIInstallation() {
        cliStatus = cliInstallation.status
        cliVersion = cliInstallation.version
        cliCanUninstall = cliInstallation.canUninstall
    }

    private func performCLIAction(_ action: () throws -> Void) {
        cliError = nil
        do {
            try action()
        } catch {
            cliError = error.localizedDescription
        }
        refreshCLIInstallation()
    }
}

// MARK: - App Checklist

/// The known apps with a checkbox each, and a button to add another. Target
/// Apps and Start with Apps share the list but keep their own selection.
private struct AppChecklist: View {
    @EnvironmentObject var appState: AppState
    let apps: [TargetApp]
    @Binding var selection: Set<String>
    /// Adds and selects the app at a URL, or says why it can't
    let add: (URL) -> String?
    @State private var addError: String?

    var body: some View {
        ForEach(apps) { app in
            HStack {
                Toggle(isOn: isSelected(app)) {
                    HStack {
                        Text(app.name)
                        if !TargetApp.isInstalled(app) {
                            Text("(not installed)")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }
                }
                if appState.customTargetApps.contains(app) {
                    Button {
                        appState.removeCustomTargetApp(app)
                    } label: {
                        Image(systemName: "minus.circle")
                    }
                    .buttonStyle(.borderless)
                    .help("Remove \(app.name) from Target Apps and Start with Apps")
                    .accessibilityLabel("Remove \(app.name)")
                }
            }
        }

        Button("Add App…") { chooseApp() }

        if let addError {
            Text(addError)
                .font(.caption)
                .foregroundColor(.orange)
        }
    }

    private func isSelected(_ app: TargetApp) -> Binding<Bool> {
        Binding(
            get: { selection.contains(app.bundleID) },
            set: { selected in
                if selected {
                    selection.insert(app.bundleID)
                } else {
                    selection.remove(app.bundleID)
                }
            }
        )
    }

    /// Lets the user pick any app on the Mac
    private func chooseApp() {
        let panel = NSOpenPanel()
        panel.title = "Choose an App"
        panel.prompt = "Add"
        panel.allowedContentTypes = [.application]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        addError = add(url)
    }
}

// MARK: - Usage Statistics

/// The opt-in switch, shared by the setup window and Settings
struct UsageStatisticsToggle: View {
    @ObservedObject var telemetry: TelemetryClient
    let source: TelemetryClient.Source

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Toggle("Share anonymous usage statistics", isOn: Binding(
                get: { telemetry.isEnabled },
                set: { telemetry.setEnabled($0, source: source) }
            ))
            Text(UsageStatisticsSection.explanation)
                .font(.caption)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// Settings > General > Usage Statistics: the switch and the exact payload
struct UsageStatisticsSection: View {
    @ObservedObject var telemetry: TelemetryClient
    @State private var showsPayload = false
    @State private var payload = ""

    static let explanation = "Off unless you turn it on. Sends PostHog one rounded summary a day: which settings and features you use, how many sessions started, and your AlwaysOn and macOS versions. Never your name, calendar events, Wi-Fi names, app names, schedule times, or anything you type. Turning it off deletes the random ID and the counts kept on this Mac."

    var body: some View {
        Section {
            UsageStatisticsToggle(telemetry: telemetry, source: .settings)

            DisclosureGroup(isExpanded: $showsPayload) {
                ScrollView {
                    Text(payload)
                        .font(.system(size: 11, design: .monospaced))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(height: 220)
            } label: {
                Text(telemetry.isEnabled ? "Show the next daily summary" : "Show what would be sent")
            }
            .onChange(of: showsPayload) { isShown in
                if isShown { payload = telemetry.previewSummaryJSON() }
            }
        } header: {
            Text("Usage Statistics")
        }
    }
}

#Preview {
    GeneralSettingsPane()
        .environmentObject(AppState())
        .frame(width: 450, height: 450)
}
