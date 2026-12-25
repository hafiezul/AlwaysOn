import SwiftUI

/// Settings pane for schedule automation
struct SmartFeaturesSettingsPane: View {
    @EnvironmentObject var appState: AppState
    @State private var newDayOff = Calendar.current.startOfDay(for: Date())
    @State private var showingCalendarDaysOff = false

    private var schedule: WorkSchedule { appState.workScheduleManager.schedule }

    /// Edits the schedule in one assignment, so it publishes and saves once
    private func updateSchedule(_ change: (inout WorkSchedule) -> Void) {
        var next = appState.workScheduleManager.schedule
        change(&next)
        appState.workScheduleManager.schedule = next
    }
    
    var body: some View {
        Form {
            // Work Schedule Section
            Section {
                Toggle("Enable Work Hours Schedule", isOn: workScheduleEnabledBinding)
                
                if appState.workScheduleManager.schedule.isEnabled {
                    // Time pickers
                    HStack {
                        Text("Start Time")
                        Spacer()
                        DatePicker("", selection: hoursBinding(start: true), displayedComponents: .hourAndMinute)
                            .labelsHidden()
                            .frame(width: 100)
                    }
                    
                    HStack {
                        Text("End Time")
                        Spacer()
                        if schedule.defaultHours.crossesMidnight {
                            Text("next day").foregroundColor(.secondary)
                        }
                        DatePicker("", selection: hoursBinding(start: false), displayedComponents: .hourAndMinute)
                            .labelsHidden()
                            .frame(width: 100)
                    }
                    
                    // Day selection
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Active Days")
                            .font(.subheadline)
                        
                        HStack(spacing: 4) {
                            ForEach(DayOfWeek.workWeekOrder) { day in
                                DayToggleButton(
                                    day: day,
                                    isSelected: appState.workScheduleManager.schedule.activeDays.contains(day.rawValue),
                                    action: {
                                        appState.workScheduleManager.schedule.toggleDay(day.rawValue)
                                    }
                                )
                            }
                        }
                    }
                    
                    Text("Start and end apply to every active day unless the day has its own hours below."
                         + (schedule.hasOvernightHours ? " An overnight shift belongs to the day it starts on." : ""))
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            } header: {
                Label("Work Hours Schedule", systemImage: "calendar.badge.clock")
            }

            if schedule.isEnabled {
                perDayHoursSection
                breakSection
                daysOffSection
                endOfDaySection
            }

            Section {
                if schedule.isEnabled {
                    // Status; the schedule only publishes at start and end, so
                    // refresh the countdown text each minute while the pane is open
                    TimelineView(.everyMinute) { _ in
                        HStack {
                            Image(systemName: appState.workScheduleManager.isWithinSchedule ? "clock.fill" : "clock")
                                .foregroundColor(appState.workScheduleManager.isWithinSchedule ? .green : .secondary)
                            Text(appState.workScheduleManager.statusDescription)
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }
                    
                }
                
                Text("Automatically enable AlwaysOn during your work hours. Work hours never replace a session that is already running. Turn on notifications in General to hear when work hours start and end.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            } header: {
                Text("Status")
            }
        }
        .formStyle(.grouped)
    }

    // MARK: - Per-day hours

    private var perDayHoursSection: some View {
        Section {
            ForEach(DayOfWeek.workWeekOrder.filter { schedule.activeDays.contains($0.rawValue) }) { day in
                let weekday = day.rawValue
                let hasOwn = schedule.hasCustomHours(forWeekday: weekday)
                // Day, then its hours, then the switch at the trailing edge, so
                // every row lines up whatever the day name's length
                HStack {
                    Text(day.name)
                    Spacer()
                    if hasOwn {
                        DatePicker("", selection: dayHoursBinding(weekday, start: true), displayedComponents: .hourAndMinute)
                            .labelsHidden()
                        Text("–").foregroundColor(.secondary)
                        DatePicker("", selection: dayHoursBinding(weekday, start: false), displayedComponents: .hourAndMinute)
                            .labelsHidden()
                        if schedule.hours(forWeekday: weekday).crossesMidnight {
                            Image(systemName: "moon.fill")
                                .foregroundColor(.secondary)
                                .help("Ends the next day")
                                .accessibilityLabel("Ends the next day")
                        }
                    } else {
                        Text(schedule.hours(forWeekday: weekday).formatted)
                            .foregroundColor(.secondary)
                    }
                    Toggle("Own hours for \(day.name)", isOn: Binding(
                        get: { schedule.hasCustomHours(forWeekday: weekday) },
                        set: { own in
                            updateSchedule { $0.setHours(own ? $0.hours(forWeekday: weekday) : nil, forWeekday: weekday) }
                        }))
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .help("Give \(day.name) its own hours")
                }
            }
            Text("Turn on a day's switch to give it its own hours, such as a shorter Friday.")
                .font(.caption)
                .foregroundColor(.secondary)
        } header: {
            Text("Hours by Day")
        }
    }

    private func dayHoursBinding(_ weekday: Int, start: Bool) -> Binding<Date> {
        minutesBinding(
            get: {
                let hours = schedule.hours(forWeekday: weekday)
                return start ? hours.startMinutes : hours.endMinutes
            },
            set: { minutes in
                updateSchedule { schedule in
                    let hours = schedule.hours(forWeekday: weekday)
                    schedule.setHours(start ? hours.settingStart(minutes) : hours.settingEnd(minutes), forWeekday: weekday)
                }
            })
    }

    // MARK: - Break

    private var breakSection: some View {
        Section {
            Toggle("Daily break", isOn: Binding(
                get: { schedule.breakTime != nil },
                set: { on in
                    updateSchedule { $0.breakTime = on ? MinuteRange(startMinutes: 12 * 60, endMinutes: 13 * 60) : nil }
                }))
            if schedule.breakTime != nil {
                HStack {
                    Text("From")
                    Spacer()
                    DatePicker("", selection: breakBinding(start: true), displayedComponents: .hourAndMinute)
                        .labelsHidden()
                    Text("to").foregroundColor(.secondary)
                    DatePicker("", selection: breakBinding(start: false), displayedComponents: .hourAndMinute)
                        .labelsHidden()
                }
            }
            Text("Work hours pause during the break: a session they started stops, and starts again when the break ends.")
                .font(.caption)
                .foregroundColor(.secondary)
        } header: {
            Text("Break")
        }
    }

    private func breakBinding(start: Bool) -> Binding<Date> {
        minutesBinding(
            get: {
                guard let range = schedule.breakTime else { return start ? 720 : 780 }
                return start ? range.startMinutes : range.endMinutes
            },
            set: { minutes in
                updateSchedule { schedule in
                    let range = schedule.breakTime ?? MinuteRange(startMinutes: 720, endMinutes: 780)
                    schedule.breakTime = (start ? range.movingStart(to: minutes) : range.settingBreakEnd(minutes)).validated
                }
            })
    }

    // MARK: - Days off

    /// Skipped days from today on, soonest first, and a skipped overnight
    /// shift that began yesterday until it would have ended
    private var upcomingDaysOff: [(key: String, date: Date)] {
        let today = WorkSchedule.dayKey(for: schedule.shiftDay(for: Date()))
        let parser = DateFormatter()
        parser.calendar = Calendar.current
        parser.locale = Locale(identifier: "en_US_POSIX")
        parser.dateFormat = "yyyy-MM-dd"
        return schedule.skippedDays.filter { $0 >= today }.sorted().compactMap { key in
            parser.date(from: key).map { (key, $0) }
        }
    }

    private var daysOffSection: some View {
        Section {
            ForEach(upcomingDaysOff, id: \.key) { dayOff in
                HStack {
                    Text(dayOff.date.formatted(date: .complete, time: .omitted))
                    Spacer()
                    Button {
                        updateSchedule { $0.setSkipped(false, on: dayOff.date) }
                    } label: {
                        Image(systemName: "minus.circle")
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel("Remove \(dayOff.date.formatted(date: .complete, time: .omitted))")
                }
            }
            HStack {
                DatePicker("Add a day off", selection: $newDayOff,
                           in: Calendar.current.startOfDay(for: Date())...,
                           displayedComponents: .date)
                Button("Add") {
                    updateSchedule {
                        $0.pruneSkippedDays(before: Date())
                        $0.setSkipped(true, on: newDayOff)
                    }
                }
                .disabled(schedule.isSkipped(newDayOff))
            }
            Button("Find Days Off in Calendar…") { showingCalendarDaysOff = true }
            Text("Work hours don't run on days off, such as holidays or vacation. Skip Today in the menu adds today. Find Days Off in Calendar suggests days your calendar shows you're out; nothing is added until you choose.")
                .font(.caption)
                .foregroundColor(.secondary)
        } header: {
            Text("Days Off")
        }
        .sheet(isPresented: $showingCalendarDaysOff) {
            CalendarDaysOffSheet(schedule: schedule) { dates in
                updateSchedule { schedule in
                    schedule.pruneSkippedDays(before: Date())
                    for date in dates { schedule.setSkipped(true, on: date) }
                }
            }
        }
    }

    // MARK: - End of the day

    private var endOfDaySection: some View {
        Section {
            Toggle("Also end sessions I started", isOn: Binding(
                get: { schedule.endsOpenSessions },
                set: { on in updateSchedule { $0.endsOpenSessions = on } }))
            Text("When the day's work hours end, also stop a session you started without an end time, so a forgotten one doesn't keep the display on overnight. Breaks don't stop it. Leave this off to stay online around the clock.")
                .font(.caption)
                .foregroundColor(.secondary)
        } header: {
            Text("When Work Hours End")
        }
    }

    // MARK: - Helpers

    /// Shows minutes from midnight in an hour-and-minute picker
    private func minutesBinding(get: @escaping () -> Int, set: @escaping (Int) -> Void) -> Binding<Date> {
        Binding(
            get: {
                let minutes = get()
                return Calendar.current.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: Date()) ?? Date()
            },
            set: { date in
                let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
                set(min(max((parts.hour ?? 0) * 60 + (parts.minute ?? 0), 0), 1439))
            })
    }
    
    // MARK: - Custom Bindings for Nested ObservableObjects
    
    private var workScheduleEnabledBinding: Binding<Bool> {
        Binding(
            get: { appState.workScheduleManager.schedule.isEnabled },
            set: { appState.workScheduleManager.schedule.isEnabled = $0 }
        )
    }
    
    private func hoursBinding(start: Bool) -> Binding<Date> {
        minutesBinding(
            get: { start ? schedule.startTimeMinutes : schedule.endTimeMinutes },
            set: { minutes in
                updateSchedule { schedule in
                    let hours = schedule.defaultHours
                    schedule.defaultHours = start ? hours.settingStart(minutes) : hours.settingEnd(minutes)
                }
            })
    }
}

// MARK: - Day Toggle Button

struct DayToggleButton: View {
    let day: DayOfWeek
    let isSelected: Bool
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            Text(day.shortName)
                .font(.caption)
                .fontWeight(isSelected ? .semibold : .regular)
                .frame(width: 32, height: 28)
                .background(isSelected ? Color.accentColor : Color.secondary.opacity(0.2))
                .foregroundColor(isSelected ? .white : .primary)
                .cornerRadius(6)
        }
        .buttonStyle(.plain)
    }
}

#Preview {
    SmartFeaturesSettingsPane()
        .environmentObject(AppState())
        .frame(width: 450, height: 600)
}
