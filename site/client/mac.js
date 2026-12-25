// A small model of AlwaysOn and of the Mac it runs on, for the page's demo.
// Time is counted in minutes since Monday 00:00 on the demo's own clock, which
// runs one minute per real second, 60 times faster than the app.

export const DAY = 1440;
export const AWAY_AFTER = 5; // idle minutes before the demo's chat app says Away
const SEND_EVERY = 0.75; // the app's default of 45 seconds
const WARN_BEFORE = 5;
const COMMAND_LIMIT = DAY; // command sessions have a 24-hour safety end

export function createMac(onEvent) {
  const mac = {
    now: 10 * 60 + 12,
    lastInput: 10 * 60 + 12,
    lastSend: -Infinity,
    session: null, // { source, label, start, end, total, paused, resumesAt, warned, token }
    online: 0,
    sent: 0,
    pulses: [], // times of the latest inputs
    note: "",
    presence: "available",
    profile: "Work",
    hours: { on: false, start: 540, end: 1020, breakOn: true, skipped: null },
  };
  let wasInHours = false;

  mac.idle = () => Math.max(0, mac.now - mac.lastInput);
  mac.active = () => Boolean(mac.session && !mac.session.paused);

  // Someone at the desk moved the mouse or pressed a key
  mac.touch = () => {
    mac.lastInput = mac.now;
    settle();
  };

  mac.start = (minutes = null, source = "manual", extra = {}) => {
    mac.session = {
      source,
      label: "",
      start: mac.now,
      end: minutes === null ? null : mac.now + minutes,
      total: minutes,
      paused: false,
      resumesAt: null,
      warned: minutes !== null && minutes <= WARN_BEFORE,
      ...extra,
    };
    mac.note = "";
    mac.lastSend = -Infinity;
    settle();
  };

  mac.stop = (note = "") => {
    if (!mac.session) return;
    mac.session = null;
    mac.note = note;
    settle();
  };

  mac.pause = (minutes = null) => {
    if (!mac.session) return;
    mac.session.paused = true;
    mac.session.resumesAt = minutes === null ? null : mac.now + minutes;
    release();
  };

  mac.resume = () => {
    if (!mac.session) return;
    mac.session.paused = false;
    mac.session.resumesAt = null;
    mac.lastSend = -Infinity;
    release();
    settle();
  };

  mac.add = (minutes) => {
    const s = mac.session;
    if (!s) return;
    if (s.end === null) {
      s.end = mac.now + minutes;
      s.total = minutes;
      s.source = "timer";
    } else {
      s.end += minutes;
      s.total += minutes;
    }
    s.warned = s.end - mac.now <= WARN_BEFORE;
    onEvent("extended");
  };

  // Work hours -----------------------------------------------------------------

  // Today's work blocks, split by the break
  mac.blocks = () => {
    const { start, end, breakOn } = mac.hours;
    if (end <= start) return [];
    if (!breakOn || start >= 780 || end <= 720) return [[start, end]];
    return [[start, 720], [780, end]].filter(([from, to]) => to > from);
  };
  const today = () => Math.floor(mac.now / DAY);
  const block = () => {
    if (!mac.hours.on || mac.hours.skipped === today() || today() % 7 > 4) return null;
    const time = mac.now % DAY;
    return mac.blocks().find(([from, to]) => time >= from && time < to) ?? null;
  };

  mac.setHours = (change) => {
    Object.assign(mac.hours, change);
    if (change.on) wasInHours = false; // turning it on mid-shift starts a session
    const s = mac.session;
    const current = block();
    if (s?.source === "hours" && current) {
      s.end = today() * DAY + current[1];
      s.total = s.end - s.start;
    }
    settle();
  };

  mac.hoursHint = () => {
    if (!mac.hours.on) return "";
    const time = mac.now % DAY;
    const blocks = mac.blocks();
    if (!blocks.length) return "";
    const current = block();
    if (current) return "Work hours until " + clock(current[1]) + (current[1] === blocks.at(-1)[1] ? "" : ", then a break");
    const skipping = mac.hours.skipped === today();
    const weekday = today() % 7;
    const next = !skipping && weekday < 5 && blocks.find(([from]) => from > time);
    const when = next ? "today" : weekday === 4 || weekday === 5 ? "Monday" : "tomorrow";
    return (skipping ? "Skipping today · " : "") + "Work hours start " + when + " at " + clock((next || blocks[0])[0]);
  };
  mac.inHours = () => Boolean(block());
  mac.skipToday = (skip) => mac.setHours({ skipped: skip ? today() : null });
  mac.skipping = () => mac.hours.on && mac.hours.skipped === today();

  // Time -------------------------------------------------------------------------

  mac.tick = (minutes) => {
    count(mac.now + minutes);
    mac.now += minutes;
    settle();
  };

  // Jump to another time today. Nobody touches the Mac in between, so the idle
  // time grows by the distance unless AlwaysOn is sending input.
  mac.jump = (time) => {
    const target = today() * DAY + time;
    const idle = mac.idle() + Math.abs(target - mac.now);
    const back = target < mac.now;
    count(target);
    mac.now = target;
    mac.lastInput = target - idle;
    mac.lastSend = -Infinity;
    if (back && mac.session) mac.session.start = Math.min(mac.session.start, target);
    settle();
  };

  // Adds the time up to `next` to today's online time, which starts over at
  // midnight and can't be longer than the day so far
  function count(next) {
    const midnight = Math.floor(next / DAY) * DAY;
    if (midnight > mac.now) mac.online = 0;
    if (mac.active()) {
      const until = Math.min(next, mac.session.end ?? next);
      mac.online += Math.max(0, until - Math.max(mac.now, midnight));
    }
    mac.online = Math.min(mac.online, next - midnight);
  }

  function release() {
    // Pausing or resuming takes a session away from whatever started it
    if (mac.session.source === "command") mac.session.token = null;
    settle();
  }

  function settle() {
    const current = block();
    if (current && !wasInHours && !mac.session) {
      wasInHours = true;
      const end = today() * DAY + current[1];
      return mac.start(end - mac.now, "hours");
    }
    wasInHours = Boolean(current);

    const s = mac.session;
    if (s?.source === "hours" && !current) {
      const over = mac.hours.on && !mac.skipping();
      return mac.stop(over ? "Work hours ended at " + clock(s.end) : "");
    }
    if (s?.source === "hours") s.end = today() * DAY + current[1];
    if (s && s.source !== "hours" && s.end !== null && mac.now >= s.end) return mac.stop("Timer ended at " + clock(s.end));
    if (s?.paused && s.resumesAt !== null && mac.now >= s.resumesAt) return mac.resume();

    if (mac.active() && mac.now - mac.lastSend >= SEND_EVERY) {
      mac.lastSend = mac.now;
      mac.lastInput = mac.now;
      mac.sent += 1;
      mac.pulses = [...mac.pulses.slice(-23), mac.now];
      onEvent("sent");
    }
    if (s && (s.source === "timer" || s.source === "until") && !s.warned && s.end - mac.now <= WARN_BEFORE) {
      s.warned = true;
      onEvent("ending");
    }

    const presence = mac.idle() >= AWAY_AFTER ? "away" : "available";
    if (presence !== mac.presence) {
      mac.presence = presence;
      onEvent("presence");
    }
    onEvent("change");
  }

  mac.commandLimit = COMMAND_LIMIT;
  return mac;
}

// 10:12 AM
export function clock(minutes) {
  const time = ((Math.floor(minutes) % DAY) + DAY) % DAY;
  const hour = Math.floor(time / 60);
  return (hour % 12 || 12) + ":" + String(time % 60).padStart(2, "0") + (hour < 12 ? " AM" : " PM");
}

// 1:02:13 or 41:12
export function countdown(minutes) {
  const total = Math.max(0, Math.round(minutes * 60));
  const pad = (value) => String(value).padStart(2, "0");
  const hours = Math.floor(total / 3600);
  const rest = Math.floor((total % 3600) / 60);
  return (hours ? hours + ":" + pad(rest) : rest) + ":" + pad(total % 60);
}

// 1h 5m
export function duration(minutes) {
  const total = Math.max(0, Math.ceil(minutes));
  const hours = Math.floor(total / 60);
  return [hours && hours + "h", (total % 60 || !hours) && (total % 60) + "m"].filter(Boolean).join(" ");
}
