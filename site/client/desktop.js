// The playable desktop: draws the model in mac.js into the page's menu, chat
// and windows, and passes clicks and commands back to it.
import { AWAY_AFTER, DAY, clock, countdown, createMac, duration } from "./mac.js";

const $ = (selector, within = document) => within.querySelector(selector);
const $$ = (selector, within = document) => [...within.querySelectorAll(selector)];
const root = document.documentElement;
const WEEKDAYS = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"];
const TICK = 250;
const roomy = matchMedia("(min-width: 1120px)");

// Write only what changed, so nothing is announced or repainted needlessly
const put = (element, text) => {
  if (element.textContent !== text) element.textContent = text;
};
const setAttr = (element, name, value) => {
  if (element.getAttribute(name) !== String(value)) element.setAttribute(name, value);
};
const el = (tag, text = "", className = "") => {
  const node = document.createElement(tag);
  node.textContent = text;
  if (className) node.className = className;
  return node;
};

export function setupDesktop() {
  const stage = $("[data-stage]");
  let steppedAway = false;
  let choosingPause = false;
  let job = null; // the command running in Terminal

  const mac = createMac((event) => {
    if (event === "presence") onPresence();
    if (event === "ending") showToast();
    if (event === "extended") hideToast();
    if (event === "sent") onSent();
  });

  // Chat --------------------------------------------------------------------------

  const log = $("[data-log]");
  const say = (who, text, time = mac.now) => {
    const line = el("li", "", who ? "from-" + who.toLowerCase() : "event");
    if (who) line.append(el("b", who));
    line.append(el("time", clock(time)), el("p", text));
    log.append(line);
    const events = $$(".event", log);
    if (events.length > 2) events[0].remove(); // so status changes don't push out the conversation
  };
  say("Jonas", "Standup moves to 10:30 today.", 588);
  say("Maya", "Can someone check the release notes?", 604);
  say("You", "On it. I'll send them back before lunch.", 609);

  let asked = false;
  function onPresence() {
    const away = mac.presence === "away";
    root.dataset.presence = mac.presence;
    put($("[data-presence-text]"), away ? "Away" : "Available");
    say("", away ? "You're shown as Away" : "You're shown as Available");
    if (away && !asked) {
      asked = true;
      setTimeout(() => mac.presence === "away" && say("Jonas", "Quick question. Are you still around?"), 2200);
    }
  }

  // Menu --------------------------------------------------------------------------

  const menu = $("[data-menu]");
  const toggle = $("[data-menu-toggle]");
  const bars = $("[data-bars]");
  const START = [[30, "30m"], [60, "1h"], [120, "2h"], [240, "4h"]];
  const ADD = [[15, "+15m"], [30, "+30m"], [60, "+1h"], [120, "+2h"]];
  const PAUSE = [[15, "15m"], [30, "30m"], [60, "1h"], [120, "2h"]];
  const SOURCES = { manual: "", timer: "Via Quick Timer", hours: "Via Work Schedule", command: "Via Command" };

  function chipMode() {
    if (!mac.session) return ["Keep online for", START, (m) => mac.start(m, "timer")];
    if (choosingPause) return ["Pause for", PAUSE, (m) => mac.pause(m)];
    if (mac.session.end !== null) return ["Add time", ADD, (m) => mac.add(m)];
    return ["Stop after", START, (m) => mac.add(m)];
  }

  let drawnChips = "";
  function drawChips() {
    const [title, options] = chipMode();
    if (drawnChips === title) return;
    drawnChips = title;
    put($("[data-chips-title]"), title);
    const box = $("[data-chips]");
    const slot = $$("button", box).indexOf(document.activeElement);
    box.replaceChildren(
      ...options.map(([minutes, text]) => {
        const chip = el("button", text, "key");
        chip.type = "button";
        chip.setAttribute("aria-label", title + " " + spoken(minutes));
        chip.addEventListener("click", () => {
          chipMode()[2](minutes);
          choosingPause = false;
          draw();
        });
        return chip;
      }),
    );
    box.children[slot]?.focus(); // the chip just pressed was replaced
  }

  function detail() {
    const s = mac.session;
    if (!s) return "";
    const from = s.source === "until" ? (s.label ? "Until · " + s.label : "Until time") : SOURCES[s.source];
    const parts = [s.resumesAt !== null && "Resumes " + clock(s.resumesAt), from, s.end !== null && "ends " + clock(s.end) + (Math.floor(s.end / DAY) > Math.floor(mac.now / DAY) ? " tomorrow" : "")];
    const line = parts.filter(Boolean).join(" · ");
    return line.charAt(0).toUpperCase() + line.slice(1);
  }

  function drawMenu() {
    const s = mac.session;
    const phase = !s ? "off" : s.paused ? "paused" : "active";
    root.dataset.session = phase;
    put($("[data-phase]"), { off: "Off", active: "Active", paused: "Paused" }[phase]);
    put($("[data-today]"), mac.online >= 1 ? duration(Math.floor(mac.online)) + " online today" : "");
    put($("[data-time]"), !s ? "" : countdown(s.end === null ? mac.now - s.start : s.end - mac.now));
    put($("[data-time-unit]"), !s ? "Not keeping you online" : s.end === null ? "elapsed" : "left");
    put($("[data-detail]"), detail());
    setAttr($("[data-ring]"), "stroke-dasharray", (!s ? 0 : s.end === null ? 100 : Math.max(0, Math.min(100, ((s.end - mac.now) / s.total) * 100)).toFixed(1)) + " 200");
    setAttr($("[data-ring-icon]"), "href", "#i-" + { off: "power", active: "radio", paused: "pause" }[phase]);
    setAttr($("[data-primary-icon]"), "href", phase === "active" ? "#i-pause" : "#i-play");
    put($("[data-primary-text]"), { off: "Keep Online", active: "Pause", paused: "Resume" }[phase]);
    if (phase !== "active") choosingPause = false;
    $("[data-primary]").classList.toggle("blue", phase !== "active"); // starting is the call to action
    $("[data-pause-for]").hidden = phase !== "active";
    setAttr($("[data-pause-for]"), "aria-expanded", choosingPause);
    $("[data-stop]").hidden = !s;
    drawChips();

    const hint = mac.note || mac.hoursHint();
    $("[data-notice]").hidden = !hint;
    put($("[data-notice-text]"), hint);
    const skip = $("[data-skip]");
    skip.hidden = Boolean(mac.note) || !(mac.skipping() || mac.inHours());
    put(skip, mac.skipping() ? "Undo" : "Skip Today");

    put($("[data-bar-left]"), s && s.end !== null && s.source !== "command" ? duration(s.end - mac.now) : "");
    put($("[data-bar-state]"), phase);
    put($("[data-clock]"), WEEKDAYS[Math.floor(mac.now / DAY) % 7] + " " + clock(mac.now));
  }

  function onSent() {
    if (mac.sent === 1) bars.replaceChildren();
    bars.append(el("i"));
    while (bars.children.length > 24) bars.firstChild.remove();
    put($("[data-last]"), clock(mac.now));

    const list = $("[data-pulse-list]");
    $(".none", list)?.remove();
    const line = el("li", "Input posted");
    line.append(el("time", clock(mac.now)));
    list.prepend(line);
    while (list.children.length > 6) list.lastChild.remove();
    put($("[data-sent]"), String(mac.sent));
  }

  $("[data-primary]").addEventListener("click", () => {
    if (!mac.session) mac.start();
    else if (mac.session.paused) mac.resume();
    else mac.pause();
    draw();
  });
  $("[data-stop]").addEventListener("click", () => {
    mac.stop();
    draw();
    $("[data-primary]").focus({ preventScroll: true });
  });
  $("[data-pause-for]").addEventListener("click", () => {
    choosingPause = !choosingPause;
    draw();
  });
  $("[data-skip]").addEventListener("click", () => {
    mac.skipToday(!mac.skipping());
    draw();
  });

  const profileRow = $("[data-profile]");
  const showProfiles = (open) => {
    $("[data-profiles]").hidden = !open;
    profileRow.setAttribute("aria-expanded", String(open));
  };
  profileRow.addEventListener("click", () => showProfiles($("[data-profiles]").hidden));
  for (const pick of $$("[data-pick]")) {
    pick.addEventListener("click", () => switchProfile(pick.dataset.pick));
  }
  function switchProfile(name) {
    if (name !== mac.profile) {
      mac.profile = name;
      mac.stop();
    }
    put($("[data-profile-name]"), name);
    for (const other of $$("[data-pick]")) other.setAttribute("aria-pressed", String(other.dataset.pick === name));
    draw();
  }

  // The menu hangs from the menu bar on wide screens and is part of the page on
  // narrow ones, where the menu bar icon scrolls to it instead.
  let tucked = false; // closed because the desktop scrolled away
  const showMenu = (open) => {
    menu.classList.toggle("shut", !open);
    toggle.setAttribute("aria-expanded", String(open));
  };
  toggle.addEventListener("click", () => {
    tucked = false;
    if (roomy.matches) return showMenu(menu.classList.contains("shut"));
    showMenu(true);
    reveal(menu);
  });
  menu.addEventListener("keydown", (event) => {
    if (event.key !== "Escape" || !roomy.matches) return;
    showMenu(false);
    toggle.focus();
  });
  new IntersectionObserver(
    ([entry]) => {
      const gone = entry.intersectionRatio < 0.45;
      stage.classList.toggle("gone", gone);
      if (!roomy.matches) return;
      if (gone && !menu.classList.contains("shut")) {
        tucked = true;
        showMenu(false);
      } else if (!gone && tucked) {
        tucked = false;
        showMenu(true);
      }
    },
    { threshold: [0, 0.45, 1] },
  ).observe($("[data-desk]"));
  roomy.addEventListener("change", () => showMenu(true));

  // Coffee ------------------------------------------------------------------------

  const mug = $("[data-coffee]");
  mug.addEventListener("click", () => {
    steppedAway = !steppedAway;
    mac.touch(); // the last thing you did before leaving, or the first when back
    draw();
  });

  function drawDesk() {
    setAttr(mug, "aria-pressed", steppedAway);
    put($("[data-coffee-label]"), steppedAway ? "I'm back" : "Get coffee");
    $("use", mug).setAttribute("href", steppedAway ? "#i-back" : "#i-coffee");

    const idle = Math.min(AWAY_AFTER, Math.floor(mac.idle()));
    const sending = mac.active();
    put(
      $("[data-idle-text]"),
      sending ? "Idle time reset by AlwaysOn" : idle === 0 && !steppedAway ? "Mac in use" : idle < AWAY_AFTER ? "Idle " + idle + " of " + AWAY_AFTER + " min" : "Idle for " + duration(Math.floor(mac.idle())),
    );
    $$(".idle-bar i").forEach((cell, index) => cell.classList.toggle("full", !sending && index < idle));

    const where = roomy.matches ? "In the AlwaysOn menu on the right" : "In the menu below";
    put(
      $("[data-coach]"),
      sending && steppedAway
        ? "You're still Available. AlwaysOn sends the input while you're gone."
        : sending
          ? "AlwaysOn is running. Now get coffee and watch your dot."
          : mac.session
            ? "Paused. AlwaysOn sends nothing until you resume."
            : mac.presence === "away"
              ? "Your team sees you as Away. " + where + ", press Keep Online."
              : steppedAway
                ? "You've left. Nobody is touching this Mac."
                : "This desktop works. Leave the Mac alone for five minutes and see what your team sees.",
    );
  }

  // Your own movement counts as input to this Mac, unless you're getting coffee
  const present = (event) => {
    if (steppedAway || event.target.closest?.("[data-scrub]")) return;
    mac.touch();
  };
  for (const type of ["pointermove", "pointerdown", "keydown", "wheel", "touchmove"]) {
    addEventListener(type, present, { passive: true });
  }

  // Windows -----------------------------------------------------------------------

  const windows = new Map($$("[data-win]").map((win) => [win.dataset.win, win]));
  let top = 10;
  let opener = null;
  const reveal = (element) => {
    element.scrollIntoView({ block: "start", behavior: matchMedia("(prefers-reduced-motion: reduce)").matches ? "auto" : "smooth" });
  };

  function open(name, from) {
    const win = windows.get(name);
    if (!roomy.matches && name !== "chat") {
      for (const other of windows.values()) if (other !== win) other.classList.remove("open");
    }
    win.classList.add("open");
    win.classList.remove("closed");
    win.style.zIndex = ++top;
    opener = from ?? null;
    if (name === "until") prepareUntil();
    drawDock();
    win.focus?.({ preventScroll: true });
    if (!roomy.matches) reveal(win);
  }
  function close(win) {
    win.classList.remove("open");
    win.classList.add("closed");
    drawDock();
    const target = opener?.isConnected && opener.offsetParent ? opener : $('.dock [data-open="' + win.dataset.win + '"]');
    target?.focus({ preventScroll: roomy.matches });
  }
  function drawDock() {
    for (const [name, win] of windows) {
      const shown = name === "chat" ? !win.classList.contains("closed") : win.classList.contains("open");
      $('.dock [data-open="' + name + '"]').classList.toggle("running", shown);
    }
  }
  for (const button of $$("[data-open]")) button.addEventListener("click", () => open(button.dataset.open, button));
  for (const win of windows.values()) {
    win.addEventListener("pointerdown", () => (win.style.zIndex = ++top));
    win.addEventListener("focusin", () => (win.style.zIndex = ++top));
    win.addEventListener("keydown", (event) => event.key === "Escape" && win.dataset.win !== "chat" && close(win));
    for (const button of $$("[data-close]", win)) button.addEventListener("click", () => close(win));
    makeDraggable(win, stage);
  }

  // Schedule ----------------------------------------------------------------------

  const scrub = $("[data-scrub-input]");
  const minutesOf = (value) => Number(value.slice(0, 2)) * 60 + Number(value.slice(3, 5));
  $("[data-hours-on]").addEventListener("change", (event) => {
    mac.setHours({ on: event.target.checked, skipped: null });
    draw();
  });
  $("[data-hours-break]").addEventListener("change", (event) => {
    mac.setHours({ breakOn: event.target.checked });
    draw();
  });
  for (const [selector, key] of [["[data-hours-start]", "start"], ["[data-hours-end]", "end"]]) {
    $(selector).addEventListener("change", (event) => {
      if (event.target.value) mac.setHours({ [key]: minutesOf(event.target.value) });
      draw();
    });
  }
  scrub.addEventListener("input", () => {
    if (!mac.hours.on) {
      $("[data-hours-on]").checked = true;
      mac.setHours({ on: true });
    }
    mac.jump(Number(scrub.value));
    draw();
  });

  let drawnBlocks = "";
  function drawSchedule() {
    const time = mac.now % DAY;
    if (document.activeElement !== scrub || Math.abs(scrub.value - time) >= 5) scrub.value = time;
    setAttr(scrub, "aria-valuetext", clock(time) + ", " + (mac.presence === "away" ? "Away" : "Available"));
    put($("[data-scrub-time]"), clock(time));
    put($("[data-scrub-state]"), mac.session?.source === "hours" ? "Work hours, session running" : mac.active() ? "Your own session is running" : mac.hours.on ? "Outside work hours, no session" : "Schedule is off");
    const blocks = mac.blocks();
    const key = JSON.stringify([blocks, mac.hours.on]);
    if (key === drawnBlocks) return;
    drawnBlocks = key;
    $("[data-day-blocks]").classList.toggle("on", mac.hours.on);
    $("[data-day-blocks]").replaceChildren(
      ...blocks.map(([from, to]) => {
        const bar = el("i");
        bar.style.left = (from / DAY) * 100 + "%";
        bar.style.width = ((to - from) / DAY) * 100 + "%";
        return bar;
      }),
    );
  }

  // Keep Online Until ---------------------------------------------------------------

  let end = 0;
  let endLabel = "";
  let byEvent = false;
  const pick = $("[data-until-pick]");
  const hhmm = (time) => {
    const t = Math.floor(time) % DAY;
    return String(Math.floor(t / 60)).padStart(2, "0") + ":" + String(t % 60).padStart(2, "0");
  };
  function setEnd(value, label = "") {
    end = Math.floor(value);
    endLabel = label;
    if (!byEvent) pick.value = hhmm(end);
    drawUntil();
  }
  function drawUntil() {
    const left = end - Math.floor(mac.now);
    put($("[data-until-time]"), clock(end));
    put($("[data-until-in]"), (Math.floor(end / DAY) > Math.floor(mac.now / DAY) ? "Tomorrow" : "Today") + " · in " + duration(left));
    put($("[data-until-go]"), "Keep Online Until " + clock(end));
  }
  function showPane(name) {
    byEvent = name === "event";
    for (const tab of $$("[data-tab]")) tab.setAttribute("aria-pressed", String(tab.dataset.tab === name));
    for (const pane of $$("[data-pane]")) pane.hidden = pane.dataset.pane !== name;
    if (byEvent) $("input", $("[data-events]")).click();
    else setEnd(mac.now + 60);
  }
  function prepareUntil() {
    const half = Math.ceil((mac.now + 5) / 30) * 30;
    const events = [["Standup", half - 30, half], ["Design review", half + 30, half + 90], ["Release call", half + 150, half + 180]];
    $("[data-events]").replaceChildren(
      ...events.map(([name, from, to], index) => {
        const label = el("label");
        const radio = el("input");
        Object.assign(radio, { type: "radio", name: "event" });
        radio.addEventListener("click", () => setEnd(to, name));
        const text = el("span", name);
        label.append(radio, text, el("small", (index ? clock(from) : "Now") + " to " + clock(to)));
        return label;
      }),
      el("p", "Sample events. The app reads your calendar only if you allow it."),
    );
    $("[data-until-label]").value = "";
    showPane("time");
  }
  for (const tab of $$("[data-tab]")) tab.addEventListener("click", () => showPane(tab.dataset.tab));
  for (const button of $$("[data-in]")) button.addEventListener("click", () => setEnd(mac.now + Number(button.dataset.in)));
  pick.addEventListener("input", () => {
    if (!pick.value) return;
    let time = Math.floor(mac.now / DAY) * DAY + minutesOf(pick.value);
    if (time <= mac.now) time += DAY;
    setEnd(time);
  });
  $("[data-until]").addEventListener("submit", (event) => {
    event.preventDefault();
    if (end <= mac.now) setEnd(mac.now + 15, endLabel);
    const label = byEvent ? endLabel : $("[data-until-label]").value.trim();
    mac.start(end - mac.now, "until", { label });
    draw();
    close(windows.get("until"));
    if (!roomy.matches) reveal($("#you"));
  });

  // Terminal ------------------------------------------------------------------------

  const screen = $("[data-screen]");
  const print = (text, bold = false) => {
    const line = el("p");
    line.append(bold ? el("b", text) : text);
    screen.append(line);
    while (screen.children.length > 60) screen.firstChild.remove();
    screen.scrollTop = screen.scrollHeight;
  };
  screen.replaceChildren();
  print("# Press Run, or type your own alwayson command.");

  function statusLine() {
    const s = mac.session;
    if (!s) return "AlwaysOn is off.";
    const at = (time) => "2026-11-" + String(9 + Math.floor(time / DAY)).padStart(2, "0") + " " + hhmm(time);
    const from = s.source === "until" ? "Until time" : SOURCES[s.source].replace("Via", "via");
    return (
      "AlwaysOn is " + (s.paused ? "paused" : "active") + (from ? " (" + from + ")" : "") +
      (!s.paused && s.end !== null ? " until " + at(s.end) : "") + (s.resumesAt !== null ? ", resuming at " + at(s.resumesAt) : "") + "."
    );
  }

  const HELP = ["start, stop, toggle, resume, status", "timer 30, pause 15, add 15", "until 17:30", "profile Home", "run -- make test"];

  function runCommand(input) {
    print("$ " + input, true);
    const [name, verb = "help", ...rest] = input.split(/\s+/);
    if (name !== "alwayson") return print("This terminal only knows alwayson. Try alwayson help.");
    const minutes = rest[0] === undefined ? null : Number(rest[0]);
    const valid = Number.isInteger(minutes) && minutes >= 1 && minutes <= 1440;
    const needsSession = () => !mac.session && (print("No session is running."), true);

    if (verb === "help") return HELP.forEach((line) => print("alwayson " + line));
    if (verb === "status") return print(statusLine()), print("Profile: " + mac.profile);
    if (verb === "run") {
      const command = rest[0] === "--" ? rest.slice(1).join(" ") : "";
      if (!command) return print("Put the command after --, like alwayson run -- make test");
      if (job) return print("A command is still running.");
      return runJob(command);
    }
    if (verb === "start") mac.start();
    else if (verb === "stop") mac.stop();
    else if (verb === "toggle") !mac.session ? mac.start() : mac.session.paused ? mac.resume() : mac.pause();
    else if (verb === "resume") {
      if (needsSession()) return;
      mac.resume();
    } else if (verb === "timer" || verb === "add" || verb === "pause") {
      if (!valid && !(verb === "pause" && minutes === null)) return print("Use whole minutes, 1 to 1440.");
      if (verb === "timer") mac.start(minutes, "timer");
      else if (needsSession()) return;
      else if (verb === "add") mac.add(minutes);
      else mac.pause(minutes);
    } else if (verb === "until") {
      const match = /^([01]?\d|2[0-3]):([0-5]\d)$/.exec(rest[0] ?? "");
      const left = match ? Number(match[1]) * 60 + Number(match[2]) - (mac.now % DAY) : 0;
      if (left <= 0) return print("Use a time later today, like alwayson until 17:30");
      mac.start(left, "until");
    } else if (verb === "profile") {
      const wanted = ["Work", "Home"].find((profile) => profile.toLowerCase() === rest[0]?.toLowerCase());
      if (!wanted) return ["Work", "Home"].forEach((profile) => print((profile === mac.profile ? "* " : "  ") + profile));
      switchProfile(wanted);
    } else return print("Unknown command. Try alwayson help.");
    print(statusLine());
  }

  function runJob(command) {
    const token = {};
    mac.start(mac.commandLimit, "command", { token, warned: true });
    const lines = command === "make test"
      ? [[1, "Running 214 tests"], [4, "  61 passed"], [7, "  128 passed"], [10, "  190 passed"], [13, "214 passed in 13 minutes"]]
      : [[1, "(pretending to run " + command + ")"], [12, "Done in 12 minutes"]];
    job = { token, start: mac.now, lines };
  }
  function stepJob() {
    if (!job) return;
    while (job.lines.length && mac.now - job.start >= job.lines[0][0]) print(job.lines.shift()[1]);
    if (job.lines.length) return;
    const owned = mac.session?.token === job.token;
    job = null;
    if (owned) mac.stop();
    print(owned ? "# The command exited, so the session ended." : "# The command exited. Your session keeps running.");
  }

  const prompt = $("[data-cmd]");
  const submit = (text) => {
    if (text.trim()) runCommand(text.trim());
    draw();
  };
  $("[data-prompt]").addEventListener("submit", (event) => {
    event.preventDefault();
    submit(prompt.value);
    prompt.value = "";
  });
  for (const button of $$("[data-try]")) button.addEventListener("click", () => submit(button.dataset.try));

  // Notification ----------------------------------------------------------------------

  const toast = $("[data-toast]");
  function showToast() {
    const icon = Object.assign(new Image(36, 36), { src: "/images/icon-64.png", alt: "" });
    const text = el("p", "AlwaysOn stops at " + clock(mac.session.end) + ".");
    text.prepend(el("b", "Session Ending Soon"));
    const more = el("button", "Add 30 Minutes", "key");
    more.type = "button";
    more.addEventListener("click", () => {
      mac.add(30);
      hideToast();
      draw();
    });
    toast.replaceChildren(icon, text, more);
    toast.classList.add("show");
  }
  function hideToast() {
    toast.classList.remove("show");
    toast.replaceChildren();
  }

  // -----------------------------------------------------------------------------------

  function draw() {
    if (!mac.session && toast.classList.contains("show")) hideToast();
    drawMenu();
    drawDesk();
    drawSchedule();
    if (windows.get("until").classList.contains("open")) drawUntil();
  }

  drawDock();
  draw();
  let last = performance.now();
  setInterval(() => {
    const now = performance.now();
    mac.tick(Math.min(now - last, 1000) / 1000); // a background tab doesn't skip ahead
    last = now;
    stepJob();
    draw();
  }, TICK);
}

function spoken(minutes) {
  return minutes < 60 ? minutes + " minutes" : minutes / 60 + (minutes === 60 ? " hour" : " hours");
}

// Windows can be moved by their title bar on the wide layout
function makeDraggable(win, stage) {
  const handle = win.querySelector("[data-drag]");
  let x = 0;
  let y = 0;
  handle.addEventListener("pointerdown", (event) => {
    if (!roomy.matches || event.button || event.target.closest("button")) return;
    event.preventDefault();
    handle.setPointerCapture(event.pointerId);
    const box = win.getBoundingClientRect();
    const area = stage.getBoundingClientRect();
    const from = { x: event.clientX - x, y: event.clientY - y };
    const min = { x: x + 120 - box.right, y: y + area.top - box.top };
    const max = { x: x + innerWidth - 120 - box.left, y: y + area.bottom - 90 - box.top };
    const move = (e) => {
      x = Math.min(max.x, Math.max(min.x, e.clientX - from.x));
      y = Math.min(max.y, Math.max(min.y, e.clientY - from.y));
      win.style.translate = x + "px " + y + "px";
    };
    handle.addEventListener("pointermove", move);
    handle.addEventListener("lostpointercapture", () => handle.removeEventListener("pointermove", move), { once: true });
  });
}
