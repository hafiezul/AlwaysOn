<p align="center">
  <img src="AlwaysOn/Resources/Assets.xcassets/AppIcon.appiconset/icon_128x128@2x.png" width="128" alt="AlwaysOn icon">
</p>

# AlwaysOn

AlwaysOn is a macOS menu bar app that keeps you shown as active in Microsoft Teams, Slack, Zoom, and other workplace apps. It does this by sending a tiny input on an interval: a 1-pixel mouse move or a Shift key press.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="screenshots/menu-dark.png">
    <img src="screenshots/menu.png" width="288" alt="The AlwaysOn menu during a timed session: a status card with 1:13:00 left, Pause and stop buttons, Add time chips, a strip of recent input attempts, and the Profile, Keep Online Until, and Settings items">
  </picture>
</p>

AlwaysOn is free. If it saves you some hassle, you can say thanks with a coffee:

<a href="https://buymeacoffee.com/hafiezul" target="_blank"><img src="https://img.shields.io/badge/Buy%20Me%20A%20Coffee-ffdd00?style=for-the-badge&logo=buy-me-a-coffee&logoColor=black" alt="Buy Me A Coffee"></a>

## At a glance

- Runs on macOS 13.0 or later.
- Needs Accessibility permission. Notifications, Location, and Calendar access are optional.
- Lives in the menu bar and has no Dock icon.
- Updates itself from GitHub Releases.

## Features

- Start, pause, resume, or stop a session from the menu bar.
- Toggle the session from any app with a global hotkey (⌥⌘K, or record your own).
- Pause for 15 minutes to 2 hours and resume on its own.
- Send mouse input, keyboard input, or alternate between them.
- Use adaptive pacing to send input only after you've been idle, which cuts wake-ups.
- Keep the Mac, or the Mac and display, awake during a session.
- Dim the built-in display while you're away, and bring it back at your first input.
- Save energy in Low Power Mode or when the Mac runs hot.
- Skip input while you're using the Mac, or while no chat or meeting app is running.
- Pause while the Mac sleeps, locks, or switches users.
- Run quick timers, or start sessions on a work hours schedule with per-day hours, overnight shifts, a daily break, and days off.
- Start a session when an app such as Zoom opens, and end it when the app quits.
- Get a warning 5 minutes before a session ends, with a button to add 30 minutes.
- Keep online or switch profiles while a macOS Focus is on.
- Keep online until a chosen time or until a calendar event ends.
- Keep online while a terminal command runs, with the `alwayson` CLI.
- Review recent input attempts in the Pulse Log.
- See daily online time for the last week in Settings > Activity.
- Optionally share anonymous, rounded usage statistics. They're off until you turn them on.
- Stop on its own after you've been away too long or the battery runs low.
- Control sessions from Shortcuts, Spotlight, Siri, and `alwayson://` links.
- Launch at login and show optional notifications.
- Save profiles for different setups, each with its own pacing, target apps, sleep prevention, safety stops, and work hours, and switch profiles when you join a Wi-Fi network.

## Getting started

### Install a release

1. Download the latest DMG from the [Releases page](../../releases/latest).
2. Open the DMG and drag `AlwaysOn.app` to Applications.
3. Launch AlwaysOn from Applications.
4. If macOS says Apple could not verify the app is free of malware, open **System Settings > Privacy & Security**, scroll to **Security**, click **Open Anyway** for AlwaysOn, then confirm **Open Anyway**. [Why?](#why-macos-asks-you-to-confirm-the-first-launch)
5. The setup window lists every permission AlwaysOn uses. Allow **Accessibility**, which is required. The others are optional: **Notifications**, **Location** (for Wi-Fi profile switching), and **Calendar** (for keeping online until a meeting ends). You can change them later in **Settings > General > Permissions**.

From then on, AlwaysOn updates itself (see [Permissions and updates](#permissions-and-updates)). AlwaysOn signs every release with the same certificate, so Accessibility access carries over to each new version.

If your current version has no **Settings > Updates > Check for Updates…** button, install the new release from the DMG once. Then remove the old AlwaysOn entry from **System Settings > Privacy & Security > Accessibility**, add `/Applications/AlwaysOn.app`, and turn it on. Later updates won't need this step.

### Build from source

You need Xcode 15 or later, Swift 5.9 or later, and the macOS 13 SDK.

```bash
git clone https://github.com/hafiezul/AlwaysOn.git
cd AlwaysOn
open AlwaysOn.xcodeproj
```

Xcode fetches the Sparkle package the first time you open the project. Build and run, then grant Accessibility permission when macOS asks.

A local build has no update signing key, so it can't update itself. **Settings > Updates** offers a manual check of the latest GitHub release instead. [CODESIGNING.md](CODESIGNING.md) explains how releases are signed and built.

## How it works

Every 45 seconds by default, AlwaysOn sends one of these inputs:

- Mouse sends a mouse event at the pointer's current position, without moving it.
- Keyboard presses and releases the Shift key.
- Alternating switches between the two.

While another app plays video (anything keeping the display awake, such as a browser, QuickTime, IINA or VLC), AlwaysOn sends the Shift key instead of mouse input, so video players don't show their controls.

Many workplace apps set your status from the macOS idle time. Each input resets it.

### Pacing

**Settings > General > Activity > Pacing** decides when AlwaysOn sends input.

- **Fixed interval** (the default) sends input every interval, whether or not you're using the Mac.
- **Adaptive** sends input only after the Mac has been idle for 1, 2 (the default), or 4 minutes. Between checks it sleeps until the next input would be due. While you type, it sends nothing and wakes about once every couple of minutes instead of every 45 seconds.

Adaptive pacing lets idle time grow past a minute, so a few things change with it:

- If your screen saver would start before the chosen idle time, AlwaysOn shortens the idle time so input arrives first.
- During a session, AlwaysOn holds a display-sleep assertion so the display doesn't sleep and lock. With a fixed interval, the input itself keeps the display on.
- AlwaysOn releases that assertion while the target-app option finds none of your apps running.

### Power use

AlwaysOn wakes the CPU only when something can change.

- Simulation pauses while the Mac sleeps or another user is switched in. When you return, AlwaysOn sends one input right away and carries on.
- By default it also pauses while the screen is locked. Most chat apps show you as Away on a locked Mac anyway, and input sent to the lock screen keeps waking the display. Turn off **Settings > General > Pause while screen is locked** to keep sending input while locked.
- The session clock ticks every second only while the menu is open or during a timer's last minute. Otherwise it wakes when the menu bar countdown changes. An unlimited session with the menu closed runs no clock at all.
- Work hours wake AlwaysOn at the schedule's start and end instead of every minute. AlwaysOn re-checks deadlines and the schedule after the Mac wakes and after a clock or time zone change.
- The target-app option listens for app launches and quits instead of scanning running apps on every tick.
- AlwaysOn checks Accessibility permission when you open the menu, start a session, and on each tick, not on a 10-second loop. While you're granting it, AlwaysOn checks every second for up to two minutes.
- Timers carry a tolerance so macOS can batch their wake-ups.
- **Save energy in Low Power Mode or when hot** is on by default. While Low Power Mode is on or the thermal state is serious, it doubles a fixed interval (up to 2 minutes) and gives wake-ups more slack. AlwaysOn learns about both from system notifications.

### Prevent sleep

**Settings > General > Power > Prevent sleep** keeps the Mac, or the Mac and display, awake during a session even when AlwaysOn sends no input. That covers times when no target app is running and commands run with `alwayson run`.

It uses a macOS power assertion, which costs nothing while held. AlwaysOn releases it when the session pauses or stops, the Mac sleeps, or another user is switched in. While the screen is locked, only the Mac stays awake. Closing the lid still puts the Mac to sleep.

### Dim the display while you're away

**Settings > General > Power > Dim display when I'm away for** fades the built-in display's backlight out after 5, 10, 15, or 30 minutes, or an hour, without input from you. It's off by default. The session keeps running, and the display stays awake, so the Mac doesn't lock.

- The display fades out over 8 seconds, once per absence. Your first key press, click, scroll, or pointer move fades it back in over a second, even halfway through the fade out. AlwaysOn's own input never brightens it.
- If you change the brightness yourself while it's fading or dark, AlwaysOn leaves it where you put it, and doesn't dim again until you've been back and gone away again. If you've already turned the display all the way down, it does nothing.
- AlwaysOn checks when it's about to send input, so the display can dim a few minutes later than the time you chose.
- It doesn't dim while another app keeps the display on, such as during a video, or while the screen is locked.
- Your brightness also comes back when the session pauses or stops, and at once, without a fade, when the Mac locks or sleeps or AlwaysOn quits. After a crash, it comes back the next time AlwaysOn opens.
- With **Pulse the keyboard light while dimmed** on (it's off by default), the keyboard light swells slowly while the display is dark, so the Mac doesn't look switched off. It starts once the display is fully dark and goes back to its own level when you return. If the keyboard light is off, or you change it, AlwaysOn leaves it alone.
- With notifications on, AlwaysOn explains the dark display the first three times you come back to it.
- External displays don't dim. macOS has no public API for the brightness of the display or the keyboard light, so a macOS update could stop either from working.

On a 16-inch M2 Pro MacBook Pro at half brightness, dimming cut the backlight from 5.3 W to 0.2 W.

### Target apps

**Settings > General > Target Apps > Only while a target app is running** skips input while none of the apps you select is running. The list offers Microsoft Teams, Teams Classic, Slack, Zoom, and Discord. **Add App…** adds any other app on your Mac, and the minus button next to an app you added removes it. A chat app open in a browser tab counts as the browser, so add the browser or install the chat as its own app.

### Start with apps

**Settings > General > Start with Apps > Start when an app opens** starts a session when an app you select opens, and ends it when the last of the selected apps quits. The list offers the same apps as Target Apps, with its own selection.

- Closing an app's window doesn't quit it. Zoom, for example, keeps running after a meeting until you quit it.
- A session that is already running or paused is left alone, and a session you stop stays stopped until a selected app opens again.
- If you pause and resume the session yourself, it becomes yours and keeps running after the app quits.
- If the last app quits during work hours, a work hours session takes over.
- A selected app that is already open starts a session when you select it, when AlwaysOn launches, and when joining a Wi-Fi network switches the profile. Switching profiles yourself never starts one.
- Apps without a Dock icon can't be added, because macOS doesn't report when they open.

## The menu

The menu opens with a status card. It shows whether AlwaysOn is keeping you online, the time left (or time elapsed, for a session with no end), what started the session, when it ends, and today's online time. A ring empties as a timed session runs out.

- **Keep Online / Pause / Resume** is the main button. Press ⌘K in the menu, or the global hotkey from any app. The stop button next to it ends the session.
- **Pause for…** (the timer button, shown while a session runs) pauses for 15 minutes, 30 minutes, 1 hour, or 2 hours, then resumes on its own. The status card shows when.
  - Resuming by hand, stopping, or starting another session cancels the scheduled resume.
  - A session's end time still applies while it's paused.
  - If the Mac sleeps past the resume time, the session resumes when the Mac wakes.
  - AlwaysOn keeps a timed pause in memory, so quitting AlwaysOn clears it.
- **Keep online for** 30m, 1h, 2h, or 4h starts a timed session in one click. During a timed session the same row becomes **Add time** (+15m to +2h). During an unlimited session it becomes **Stop after**.
- Short notices explain the current state. They say why the last session ended (a timer, work hours, a Focus turning off, your apps quitting, a revoked permission, or a safety stop). They also say when simulation is waiting for a target app and when work hours next start or end. On a workday, **Skip Today** next to the work hours notice turns off today's work hours, and **Undo** brings them back.
- A strip of the latest input attempts shows what AlwaysOn has been sending. Click it to open the Pulse Log.

**Settings > General > Activity > Global hotkey** turns the system-wide shortcut on or off. Click the shortcut to record a new one. It must include ⌘, ⌥, or ⌃ unless it's a function key. Esc cancels recording, and **Reset** returns to ⌥⌘K. If another app already uses the shortcut, Settings tells you.

**Settings > General > Menu Bar** shows either the icon alone or the icon with the time left. With the icon alone, AlwaysOn wakes for a timed session only when it ends.

## Keep online until a set time

Choose **Keep Online Until…** in the menu to start a session now that stops at a time you pick. The window has two tabs.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="screenshots/keep-online-until-dark.png">
    <img src="screenshots/keep-online-until.png" width="400" alt="The Keep Online Until window on the Time tab, showing an end time one hour away, quick picks from +15m to +4h, a date and time picker, a label field, and a Keep Online Until button">
  </picture>
</p>

- **Time** shows the chosen end time in large type, with how far away it is. Use a quick pick (**+15m** to **+4h**, or **End of work hours** while work hours are under way), or pick any date and time. You can add a label.
- **Calendar Event** lists events after you choose **Load Calendar Events**. Pick a timed event that is in progress (marked **Now**) or starts in the next 24 hours. The session takes the event's title as its label and stops when the event ends.

The start button names the result, for example **Keep Online Until 5:30 PM**.

AlwaysOn copies the end time when the session starts. If the event later moves or gets shorter in Calendar, the session keeps the copied time. AlwaysOn doesn't detect meetings or start sessions for them on its own.

While the session runs, the menu shows its end date and time and a countdown. The end time is fixed:

- If you pause, the session still ends at that time. Resuming continues toward the same end time.
- If AlwaysOn quits during the session, it resumes the session on relaunch only if the end time is still in the future.
- **Cancel Timer** removes the end time and keeps the session running with no limit.

AlwaysOn won't start the session if the time has passed or Accessibility permission is missing. In both cases the current session keeps running unchanged.

AlwaysOn asks for calendar access only when you choose **Load Calendar Events**. It reads event titles and times and never changes your calendar. If you deny access, the **Time** tab still works. To allow access later, open **System Settings > Privacy & Security > Calendars**. On macOS 14 and later AlwaysOn needs **Full Access**, because add-only access can't read events.

## Before a session ends

With notifications on, AlwaysOn warns you 5 minutes before a running session reaches its end time. **+30 Minutes** in the notification moves the end later, and **Let It End** leaves it. This covers timers, Until sessions, and any other session with an end time. There is no warning when a session is set to end within 5 minutes, while it's paused, when work hours end, or for the 24-hour limit of a command session.

## Check what AlwaysOn sent

Click the activity strip in the menu to open the Pulse Log. It shows totals for Posted, Skipped, Paused, and Problems, a timeline of the last 60 attempts, and a list you can filter by category. Each entry shows its time, its outcome, and the reason.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="screenshots/pulse-log-dark.png">
    <img src="screenshots/pulse-log.png" width="460" alt="The Pulse Log window with totals for Posted, Skipped, Paused, and Problems, a colored timeline of the last 60 attempts, category filters, and a list of recent input attempts">
  </picture>
</p>

- **Input posted** means AlwaysOn sent the mouse or Shift input.
- **Skipped: user active** means you used the Mac recently. That's within the last 30 seconds with **Only simulate when idle**, or within the idle time you chose for adaptive pacing.
- **Skipped: no target app** means none of your chosen chat or meeting apps was running while that option was on.
- **Input creation failed** means macOS didn't create the input event.
- **Input had no effect** means AlwaysOn posted the input, but the Mac's idle time didn't reset by the next attempt. See [Your status still goes idle](#your-status-still-goes-idle).
- **Paused: Mac asleep, locked, or switched user** means simulation stopped until the Mac is in use again.
- **Stopped: Accessibility permission missing** means someone revoked the permission, so the session stopped.
- **Stopped: away limit reached** and **Stopped: low battery** mean a [safety stop](#safety-stops) ended the session.

The list shows the newest 200 entries. The totals count from launch or the last clear, and **Clear Log** resets both. The log lives in memory and disappears when AlwaysOn quits. It records what AlwaysOn sent, not the status Teams, Slack, or other apps show.

## Work hours

**Settings > Schedule** starts a session when work hours begin. When they end, it stops a session that work hours started. Sessions you started keep running unless you turn on **Also end sessions I started**.

- An end time earlier than the start makes an overnight shift, such as 10:00 PM to 6:00 AM. The shift belongs to the day it starts on, so with Friday active, Friday's shift runs into Saturday morning.
- **Hours by Day** gives a weekday its own hours, such as a shorter Friday. Other days use the default start and end.
- **Break** pauses work hours at the same time every day, such as lunch. A session that work hours started stops at the break and starts again when the break ends.
- **Days Off** lists dates with no work hours, such as holidays. **Skip Today** in the menu adds today. After midnight in an overnight shift it reads **Skip This Shift** and skips the one under way. AlwaysOn clears past dates on its own.
  - **Find Days Off in Calendar…** looks at the next 60 days and lists workdays whose work hours are fully covered by an out-of-office event or an all-day event. Out-of-office days start ticked; other all-day events start unticked. Only the days you choose are added, and AlwaysOn saves the dates, not the events. It asks for calendar access the first time you use it, and never reads your calendar otherwise.
- **Also end sessions I started** stops a session with no end time when the day's work hours end, so a forgotten one doesn't keep the display on overnight. It's off by default. Breaks, **Skip Today**, and schedule edits don't stop these sessions, and neither do timers, Until, command, Focus, or app sessions, which have their own end. A session you start after work hours runs until the next workday's end.

Work hours wake AlwaysOn only at the next start, break, or end.

## Focus filters

Add AlwaysOn to a Focus in **System Settings > Focus > (a Focus) > Focus Filters**, then choose **Keep Me Online**, a profile, or both.

- When the Focus turns on, AlwaysOn switches to the chosen profile. Like any profile switch, this stops the current session. With **Keep Me Online**, AlwaysOn then starts a session if none is running.
- When the Focus turns off, AlwaysOn stops the session the Focus started and returns to the previous profile, unless you picked another profile in the meantime. If your own session is running, the switch back waits until it ends, and the menu says so. If you pause and resume a Focus session yourself, it becomes yours and keeps running.
- AlwaysOn re-reads the Focus at launch, after the Mac wakes, and when you open the menu, so it catches changes it missed.

## Profiles

A profile holds the settings for one place or setup. **Settings > Profiles** lists them; click one to switch to it, which stops the current session. Changes you make in Settings are saved to the active profile.

Each profile keeps its own activity interval and input method, pacing, **Only simulate when idle**, auto-disable timer, target apps, apps that start a session, **Prevent sleep**, both safety stops, work hours, and Wi-Fi networks. The global hotkey, the menu bar style, permissions, notifications, and launch at login are the same for every profile.

Right-click a profile and choose **Duplicate** to copy it. The copy has the same settings but no Wi-Fi networks, because a network belongs to one profile. When you update from a version where these settings were shared, every profile starts with the values you had.

## Switch profiles by Wi-Fi network

Turn on **Settings > Profiles > Switch profiles by Wi-Fi network**. While connected to a network, click a profile's Wi-Fi button and choose **Use on "network"**. Joining that network later switches to that profile. Each network belongs to one profile.

- A running or paused session always finishes first. The menu names the profile that will apply when it ends.
- A network applies its profile once per join. If you pick another profile by hand, it stays until you join a different network.
- If the new profile's work hours are under way, its schedule starts the session.

macOS shows Wi-Fi network names only to apps with Location access, so turning this on asks for it. AlwaysOn reads the network name and never your position. macOS reports network changes as events, so AlwaysOn doesn't poll.

## Activity history

**Settings > Activity** shows today's online time, the total for the last 7 days, and a daily chart. The chart splits each day by what started the session: manual, work hours, timer, Until, command, Focus, or app. The menu shows today's total next to the status.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="screenshots/settings-activity-dark.png">
    <img src="screenshots/settings-activity.png" width="480" alt="The Activity settings pane with today's online time, the last 7 days, the daily average, and a bar chart of the past week split into work hours, timer, Until, command, and Focus sessions">
  </picture>
</p>

Online time counts while a session is active and the Mac is awake. Time paused for sleep, a locked screen, or a switched-out user doesn't count.

History stays on this Mac in `~/Library/Application Support/AlwaysOn/activity-history.json` and keeps the last 30 days. AlwaysOn writes it when a session starts or stops, plus a checkpoint at most every 5 minutes. **Clear History…** deletes it.

## Safety stops

**Settings > General > Safety** has two optional limits that end a session on their own. Both are off by default.

- **Stop after I'm away for** 1, 2, 4, or 8 hours ends the session once you haven't touched the keyboard or mouse for that long. AlwaysOn tells your input apart from its own, so its input doesn't reset the clock. Starting or resuming a session counts as being present.
- **Stop on low battery** at 10, 20, 30, or 50% ends the session when the battery drops to that level while unplugged, and won't start a session below it. AlwaysOn follows the power source through macOS notifications instead of polling.

A safety stop shows in the menu and the Pulse Log. With notifications on, it also sends a notification.

## Shortcuts, Siri, and links

### Shortcuts

AlwaysOn adds these actions to the Shortcuts app:

- **Keep Online**, with optional minutes (1 to 1440)
- **Keep Online Until** a date and time, with an optional label
- **Pause or Resume**, which returns whether AlwaysOn is now active
- **Pause For**, with optional minutes (1 to 1440), which resumes on its own
- **Resume Session**, which resumes a paused session and returns whether AlwaysOn is now active
- **Add Time**, with minutes (1 to 1440), which moves the session's end later or gives an unlimited session an end
- **Stop Session**
- **Switch Profile**, which stops the current session, the same as switching from the menu
- **Get Status**, which returns whether AlwaysOn is active

They follow the same rules as the `alwayson://` links and report an error if Accessibility permission is missing. In Spotlight and Siri, say "Start AlwaysOn", "Keep me online with AlwaysOn", "Stop AlwaysOn", or "AlwaysOn status".

### Links for launchers

AlwaysOn registers the `alwayson://` URL scheme, so launchers like Raycast and Alfred can control it:

- `alwayson://start` starts a session.
- `alwayson://stop` stops the session.
- `alwayson://toggle` starts or pauses.
- `alwayson://timer?minutes=30` keeps you online for 30 minutes. Leave out `minutes` to use the profile's default.
- `alwayson://pause?minutes=15` pauses a running session and resumes it after 15 minutes (1 to 1440). Leave out `minutes` to pause until you resume.
- `alwayson://resume` resumes a paused session.
- `alwayson://add?minutes=15` adds 15 minutes (1 to 1440) to the current session, running or paused.
- `alwayson://until?date=2026-11-09T17:30:00Z` keeps you online until an ISO 8601 date and time in the future.
- `alwayson://profile?name=Work` switches to the profile with that name, which stops the current session. Names match without regard to case, and an unknown name does nothing.

## Keep online while a command runs

AlwaysOn.app includes a native `alwayson` command-line tool. It needs the installed app, with Accessibility permission already granted. It doesn't need Python.

### Install the CLI

Open **Settings > General > Command Line Tool** and click **Install**. The section shows whether the tool is installed, its path, and the bundled version and build. **Uninstall** removes this app's link. If another copy of AlwaysOn owns the link, **Use This App** points it at the current copy.

You can also install from the terminal:

```bash
"/Applications/AlwaysOn.app/Contents/Helpers/alwayson" install
# If ~/.local/bin is not on your PATH, add this to your shell configuration:
export PATH="$HOME/.local/bin:$PATH"
```

`install` creates a symlink in `~/.local/bin`, or in the directory you pass with `--directory PATH`. It won't replace files or symlinks it didn't create. `alwayson uninstall [--directory PATH]` removes only this app's link.

The symlink points into the app bundle, so it keeps working when you replace the app at the same path. `alwayson --version` (or `alwayson version`) prints that app's version and build. The CLI has no version of its own. Commands always go to the app that owns the link, even with several copies of AlwaysOn installed. Your shell needs `~/.local/bin` on PATH only to find `alwayson` by name.

### Commands

```bash
alwayson start
alwayson stop
alwayson toggle
alwayson timer 30        # whole minutes, 1 to 1440
alwayson pause [15]      # optional whole minutes, 1 to 1440
alwayson resume
alwayson add 15          # whole minutes, 1 to 1440
alwayson until 17:30     # or an ISO 8601 date and time
alwayson status          # add --json for scripts
alwayson profile [NAME]  # switch profile, or list profiles with no name
alwayson run -- make test
alwayson run --pid 4242  # until process 4242 exits
```

`until HH:MM` must be later today. It never rolls over to tomorrow.

When AlwaysOn is running, each command waits up to two seconds for AlwaysOn to report the result. It then prints the new status and exits 0. If AlwaysOn got the request but didn't apply it (for example, without Accessibility permission, or `pause` with no running session), the command says why and exits 3. If AlwaysOn wasn't running, the command opens it, says the result can't be confirmed yet, and exits 0. Check with `alwayson status`.

### Check status

`alwayson status` prints whether AlwaysOn is active, paused, or off, what started the session, when it ends, and the active profile. `alwayson status --json` prints the same as one JSON object with the fields `state`, `source`, `endsAt`, `resumesAt`, `isSuspended`, `hasAccessibilityPermission`, `profile`, and `profiles`. Both exit with status 1 when AlwaysOn isn't running.

AlwaysOn keeps this status in `~/Library/Application Support/AlwaysOn/status.json`. It rewrites the file when something changes and deletes it on quit. The file stays on your Mac.

`alwayson profile` lists your profiles and marks the active one. `alwayson profile NAME` switches to that profile, which stops the current session.

### Run a command

Put the command after `--`:

```bash
alwayson run -- make test
alwayson run -- python3 long_job.py
```

The helper runs the command with its arguments unchanged and without a shell. Output streams to your terminal as the command writes it, and the helper exits with the command's exit status. If a signal kills the command, the exit status is 128 plus the signal number, as in a shell.

To cover a command that's already running, pass its process ID instead: `alwayson run --pid 4242`. Find the ID with `pgrep -f long_job.py`, or `echo $!` right after starting a job in the background. The helper holds the same command session as `run --` and releases it when that process exits, then exits 0. Ctrl-C, SIGTERM, or SIGHUP stop the wait and release the session without touching the process, and the helper exits with 128 plus the signal number.

### How the helper starts and stops sessions

Before the command starts, the helper opens `alwayson://run?token=UUID`. After the command exits, it opens `alwayson://finish?token=UUID` with the same token. Each run gets a new token. AlwaysOn ignores a `run` or `finish` URL with a missing, malformed, or reused token.

- A `run` request replaces the current session, and the menu shows the session's end time. If Accessibility permission is missing, AlwaysOn asks for it and keeps the current session.
- A `finish` request stops the session only if its token matches the current command session.
- The latest command wins. When overlapping commands finish, an older command can't stop a newer session.
- Pausing, resuming, starting another session, cancelling the timer, stopping, or switching profiles takes the session away from the command. A later `finish` from that command does nothing.
- After you pause and resume, the session keeps the command's 24-hour safety end time.

Ctrl-C goes straight to the command. The helper waits for the command to exit, then releases the session. If the helper itself gets SIGTERM (from `kill`, for example) or SIGHUP (when the terminal closes, for example), it passes the signal to the command and still releases the session.

### Limits

- Confirmation comes from the status file, not a reply from the app. A request that matches the state AlwaysOn was already in (for example, `start` while active) counts as confirmed.
- If the helper exits without sending `finish` (after SIGKILL, for example), the session stops at its 24-hour safety end time.
- Command sessions don't resume after AlwaysOn relaunches.
- `run --pid` can't report the process's own exit status, and like any command session it stops at the 24-hour safety end time.
- AlwaysOn prevents idle sleep during a command only when **Settings > General > Power > Prevent sleep** is on, or when its input keeps the Mac awake. Closing the lid always puts the Mac to sleep.

### Develop the CLI

```bash
swift build --package-path CLI
python3 CLI/Tests/acceptance.py CLI/.build/debug/alwayson
```

The package has no external dependencies. The tests copy the built executable into app fixtures and swap the system URL opener for a stub through `ALWAYSON_URL_OPENER`. On macOS, real requests go through Launch Services with running-app substitution turned off.

A build outside the app bundle supports `help` and `version` but refuses to install or send commands. Install the full app for those. The CLI package builds on Linux, but the macOS app doesn't run there.

## Permissions and updates

- AlwaysOn needs Accessibility permission to send keyboard and mouse input.
- Calendar access is optional. AlwaysOn asks for it only when you allow it in the setup window or load events in the **Keep Online Until…** window.
- Location access is optional. AlwaysOn asks for it only to read Wi-Fi network names for profile switching.
- AlwaysOn checks [GitHub Releases](../../releases/latest) for updates once a day and offers to install them. The check goes through the AlwaysOn site, which counts it (see [Usage statistics](#usage-statistics)) and passes it on to GitHub. In **Settings > Updates** you can check now, turn off the daily check, or have updates download and install on their own.
- AlwaysOn installs an update only if its EdDSA signature matches the key built into the app.
- AlwaysOn signs releases with its own certificate, not an Apple Developer ID, so macOS asks you to confirm the first launch. See [Why macOS asks you to confirm the first launch](#why-macos-asks-you-to-confirm-the-first-launch).
- AlwaysOn collects no data unless you turn on usage statistics. See [Usage statistics](#usage-statistics).

### Why macOS asks you to confirm the first launch

AlwaysOn is free and open source. Apple only notarizes apps from paid Apple Developer members (US$99 a year), so AlwaysOn signs its releases with its own certificate instead.

- macOS can't tell who made the app, so the first launch needs **Open Anyway**. Updates after that install without asking.
- Every release is signed with the same certificate, so Accessibility access carries over from one version to the next.
- Every release is built from this repository by a public GitHub Actions workflow, and you can read the code that goes into it.

[CODESIGNING.md](CODESIGNING.md) has the technical details.

## Usage statistics

Usage statistics are off unless you turn them on, in the setup window or in **Settings > General > Usage Statistics**. If you haven't turned them on, the menu may ask at most twice, 30 days apart, and never while a session runs. The setup window's switch counts as the first time. Turning statistics off, or answering the second time, ends the asking. When they're on, AlwaysOn sends these events to [PostHog](https://posthog.com):

- `telemetry_enabled` when you turn statistics on, and where you did it: setup, Settings, or the menu.
- `app_updated` on the first launch of a new version, with the version you updated from.
- `first_session_started` for your first session after turning statistics on, with how it started (manual, timer, work hours, and so on).
- `daily_summary` once a day: the settings you use (pacing, input method, safety stops, power options, and which features are on), counts of sessions started, sessions that ended on their own, and failed inputs since the last summary, and your online time in the last 24 hours. Counts and times are rounded into ranges such as "2-5" or "1-2h".

Every event also carries your AlwaysOn version, your macOS version (major and minor only), and whether the Mac uses Apple silicon or Intel. Events are tied to a random ID that AlwaysOn makes when you turn statistics on. The ID isn't derived from your Mac or your account.

AlwaysOn never sends your name, profile names, Wi-Fi network names, calendar events, which apps you run or target, schedule times, your hotkey, or anything you type. Events ask PostHog not to look up a location or build a person profile, and PostHog discards the sender's IP address instead of storing it with events. To see the exact next summary, expand **Show the next daily summary** under the switch in Settings.

Turning statistics off stops sending and deletes the random ID and the counts kept on your Mac. If you turn them on again, AlwaysOn starts with a new, unlinked ID. Builds you make yourself in the Debug configuration print events to the console instead of sending them.

### Update checks

Separately from usage statistics, the AlwaysOn site counts update checks, so it's possible to know roughly how many copies are in use and which versions they run. Each check, about once a day, tells the site three things: your AlwaysOn version, your macOS version (major and minor only), and whether the Mac uses Apple silicon or Intel. AlwaysOn makes no ID for this and stores nothing for it. The site passes the check to PostHog as an `update_check` event, labelled with a hash of your address and the check's user agent that changes every day, plus the country Cloudflare reports. PostHog never receives your address, and one day's checks can't be linked to the next. To stop these counts, turn off **Check for updates automatically** in **Settings > Updates**; checks you start yourself are still counted. Versions before 1.16.0 read updates from GitHub directly and aren't counted.

After two weeks and ten sessions, the menu asks once whether you'd like to star AlwaysOn on GitHub. It never asks again, whichever you choose.

## Troubleshooting

### macOS says the app could not be verified

Launch AlwaysOn once. Then open **System Settings > Privacy & Security**, scroll to **Security**, click **Open Anyway** for AlwaysOn, and confirm **Open Anyway**. macOS remembers this choice for later launches. This happens because AlwaysOn isn't notarized by Apple; see [why](#why-macos-asks-you-to-confirm-the-first-launch).

### Accessibility permission isn't working

This can happen once when you move from an older release to one that updates itself, or after you build the app yourself. Remove any old AlwaysOn entry from **System Settings > Privacy & Security > Accessibility**, add `/Applications/AlwaysOn.app`, turn it on, and relaunch AlwaysOn.

### Your status still goes idle

Check that Accessibility permission is on and that AlwaysOn shows an active session. Open the Pulse Log to see whether AlwaysOn is posting input or skipping it. Also check whether a custom status in your chat app overrides your presence.

If the Pulse Log shows **Input had no effect**, macOS is dropping AlwaysOn's input even though the permission looks on. Remove AlwaysOn from **System Settings > Privacy & Security > Accessibility**, add `/Applications/AlwaysOn.app` again, turn it on, and relaunch AlwaysOn.

### Report a problem

Open **Settings > About** and click **Copy Diagnostics**. Then click **Report Issue** and paste it into the Diagnostics field. The report has your AlwaysOn and macOS versions, your settings as on/off choices, and AlwaysOn's last 30 input attempts with how long ago each happened. It never includes profile names, Wi-Fi networks, target apps, calendar events, schedule times, or your hotkey. Nothing is sent until you paste it yourself.

## License

MIT License. See [LICENSE](LICENSE).

## Contributing

Open an issue, start a discussion, or send a pull request on GitHub.
