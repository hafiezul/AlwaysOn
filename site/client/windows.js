// The desktop's window manager: opening, placing, stacking, moving and closing
// windows, and keeping the address in step so links and Back work.
import { layout, onLayout } from "./layout.js";

const $ = (selector) => document.querySelector(selector);
const GAP = 12;
const GRID = 14;

// Each window's address. #download is kept for /download, which also starts one.
const HASHES = {
  hours: "work-hours",
  until: "until",
  term: "terminal",
  pulse: "pulse-log",
  install: "install",
  help: "how-it-works",
  shots: "screenshots",
  about: "about",
};
const nameFor = (hash) => (hash === "#download" ? "install" : Object.keys(HASHES).find((name) => "#" + HASHES[name] === hash));

const windows = new Map([...document.querySelectorAll("[data-win]")].map((win) => [win.dataset.win, win]));
const stage = $("[data-stage]");
const shelf = $("[data-shelf]");
const openers = new Map();
const hooks = new Map();
const spots = new Map(); // where each window is, { x, y } within the stage
let stack = []; // open windows, front last
let addressed = null; // the window named in the address
let ignorePop = false;

export const isOpen = (name) => (name === "chat" ? !windows.get(name).classList.contains("closed") : windows.get(name).classList.contains("open"));
export const onOpen = (name, hook) => hooks.set(name, hook);

// Scrolls to an element, on the layout that scrolls
export function reveal(element) {
  if (layout() !== "page") return;
  const calm = matchMedia("(prefers-reduced-motion: reduce)").matches;
  element.scrollIntoView({ block: "start", behavior: calm ? "auto" : "smooth" });
}

export function setupWindows() {
  document.addEventListener("click", (event) => {
    const link = event.target.closest?.("[data-open]");
    if (!link || event.metaKey || event.ctrlKey || event.shiftKey) return;
    event.preventDefault();
    const name = link.dataset.open;
    // On a phone the dock works like tabs: the open one goes back to the desktop
    if (layout() === "phone" && isOpen(name) && shelf.contains(link)) return closeWindow(name);
    openWindow(name, link);
  });
  addEventListener("keydown", (event) => {
    if (event.key !== "Escape" || event.defaultPrevented) return;
    const inside = event.target.closest?.("[data-win]")?.dataset.win;
    const name = inside && inside !== "chat" ? inside : stack.filter((other) => other !== "chat").at(-1);
    if (name && layout() !== "page") closeWindow(name);
  });
  for (const [name, win] of windows) {
    win.addEventListener("pointerdown", () => raise(name));
    win.addEventListener("focusin", () => raise(name));
    for (const button of win.querySelectorAll("[data-close]")) button.addEventListener("click", () => closeWindow(name));
    makeDraggable(name, win);
  }
  raise("chat");
  onLayout(settle);

  addEventListener("popstate", () => {
    if (ignorePop) return void (ignorePop = false);
    const name = nameFor(location.hash);
    if (addressed && addressed !== name) closeWindow(addressed, { address: false });
    if (name) openWindow(name, null, { address: false });
    addressed = name ?? null;
  });
  const linked = nameFor(location.hash);
  if (linked) {
    openWindow(linked, null, { address: false });
    addressed = linked;
  }
  drawShelf();
}

export function openWindow(name, from = null, { address = true } = {}) {
  const win = windows.get(name);
  const fresh = !isOpen(name);
  if (from && !win.contains(from)) openers.set(name, from.closest("[data-win]") && layout() === "phone" ? null : from);
  if (layout() === "phone") {
    for (const other of [...stack]) if (other !== name && other !== "chat") hide(other);
  }
  if (fresh) hooks.get(name)?.();
  win.classList.remove("closed");
  win.classList.add("open");
  raise(name);
  if (fresh) place(name);
  if (address && name !== "chat") writeAddress(name);
  drawShelf();
  if (!win.contains(document.activeElement)) win.focus({ preventScroll: true });
  reveal(win);
}

// Closes a window, or every window but the chat
export function closeWindow(name, { address = true } = {}) {
  if (!name) {
    for (const other of [...stack]) if (other !== "chat") closeWindow(other, { address });
    return;
  }
  if (!isOpen(name)) return;
  const win = windows.get(name);
  const hadFocus = win.contains(document.activeElement);
  hide(name);
  drawShelf();
  if (hadFocus) returnFocus(name);
  if (!address || addressed !== name) return;
  addressed = null;
  if (history.state?.window) {
    ignorePop = true; // step back over the entry this window added
    history.back();
  } else {
    history.replaceState(null, "", location.pathname + location.search);
  }
}

function hide(name) {
  const win = windows.get(name);
  win.classList.remove("open", "front");
  if (name === "chat") win.classList.add("closed");
  stack = stack.filter((other) => other !== name);
  if (stack.length) raise(stack.at(-1));
}

function returnFocus(name) {
  const visible = (element) => element?.isConnected && element.getClientRects().length > 0;
  const next = stack.filter((other) => other !== "chat").at(-1);
  const target = [openers.get(name), next && windows.get(next), shelf.querySelector('[data-open="' + name + '"]'), $("[data-menu-toggle]")].find(visible);
  target?.focus({ preventScroll: layout() !== "page" });
}

// At most one history entry is added however many windows are opened, so Back
// closes the latest one and the next Back leaves the page.
function writeAddress(name) {
  const url = "#" + HASHES[name];
  if (addressed === name) return;
  if (addressed || history.state?.window) history.replaceState(history.state, "", url);
  else history.pushState({ window: true }, "", url);
  addressed = name;
}

function raise(name) {
  if (!isOpen(name)) return;
  stack = [...stack.filter((other) => other !== name), name];
  stack.forEach((other, index) => {
    const win = windows.get(other);
    win.style.zIndex = 10 + index;
    win.classList.toggle("front", index === stack.length - 1);
  });
}

function drawShelf() {
  for (const button of shelf.querySelectorAll("[data-open]")) button.classList.toggle("running", isOpen(button.dataset.open));
  // On a phone a sheet covers the first screen, so nothing under it takes focus
  const covered = layout() === "phone" && stack.some((name) => name !== "chat");
  for (const part of stage.children) {
    if (part.matches(".copy, .chat, .coffee, .menu")) part.inert = covered;
  }
}

// Placing ------------------------------------------------------------------------

const floats = () => layout() === "wide" || layout() === "tablet";

// A window's title bar stays between the menu bar and the dock, and enough of
// it stays on screen to drag it back
function clampSpot(win, x, y) {
  const floor = shelf.firstElementChild.getBoundingClientRect().top - stage.getBoundingClientRect().top;
  const show = Math.min(200, win.offsetWidth);
  return {
    x: Math.min(stage.clientWidth - show, Math.max(show - win.offsetWidth, x)),
    y: Math.min(floor - 48, Math.max(0, y)),
  };
}

function put(name, x, y) {
  const win = windows.get(name);
  const spot = clampSpot(win, x, y);
  spots.set(name, spot);
  win.style.translate = Math.round(spot.x - win.offsetLeft) + "px " + Math.round(spot.y - win.offsetTop) + "px";
}

// Finds the spot that covers the least of what matters: the menu, the download
// button, and for a demo window the presence dot. A window to read may cover the
// chat, but leaves the headline alone.
function place(name) {
  if (!floats() || name === "chat") return;
  const win = windows.get(name);
  const area = stage.getBoundingClientRect();
  const box = (element) => {
    const rect = element.getBoundingClientRect();
    return { x: rect.x - area.x, y: rect.y - area.y, w: rect.width, h: rect.height };
  };
  const roomy = ({ x, y, w, h }) => ({ x: x - GAP, y: y - GAP, w: w + GAP * 2, h: h + GAP * 2 });
  const floor = box(shelf.firstElementChild).y;
  const demo = ["hours", "until", "term", "pulse"].includes(name);
  const keep = [
    [box($(".copy .btn")), 9],
    [roomy(box($(".copy"))), demo ? 3 : 8],
    [roomy(box($(".coffee"))), 4],
    [box($(".menu")), 40],
    [box($("#you")), demo ? 12 : 0],
    ...stack.filter((other) => other !== name).map((other) => [box(windows.get(other)), other === "chat" ? (demo ? 0.3 : 0) : 2]),
  ];
  const w = win.offsetWidth;
  const h = win.offsetHeight;
  const right = Math.max(GAP, area.width - w - GAP);
  const bottom = Math.max(GAP, floor - h - GAP);
  // Centred in the chat's column, whether or not the chat is open
  const left = layout() === "wide" ? box($(".copy")).x + box($(".copy")).w : 0;
  const menu = box($(".menu"));
  const edge = layout() === "wide" && menu.w ? menu.x : area.width;
  const home = { x: left + (edge - left - w) / 2, y: bottom };
  let best = null;
  for (let y = GAP; y <= bottom; y += GRID) {
    for (let x = GAP; x <= right; x += GRID) {
      let cost = Math.hypot(x - home.x, y - home.y) * 12;
      for (const [part, weight] of keep) {
        const across = Math.min(x + w, part.x + part.w) - Math.max(x, part.x);
        const down = Math.min(y + h, part.y + part.h) - Math.max(y, part.y);
        if (across > 0 && down > 0) cost += across * down * weight;
      }
      if (!best || cost < best.cost) best = { x, y, cost };
    }
  }
  put(name, best.x, best.y);
}

// After a resize: a new layout places windows afresh, otherwise they keep their
// spot unless it's now out of reach
function settle(changed) {
  for (const [name, win] of windows) {
    if (changed || !floats()) {
      win.style.translate = "";
      spots.delete(name);
    }
    if (!floats() || !isOpen(name)) continue;
    const spot = spots.get(name);
    if (spot) {
      const roomX = Math.max(0, stage.clientWidth - win.offsetWidth);
      put(name, Math.min(spot.x, roomX), spot.y);
    } else place(name);
  }
  if (changed && layout() === "phone") {
    const front = stack.filter((name) => name !== "chat").at(-1);
    for (const other of [...stack]) if (other !== front && other !== "chat") hide(other);
  }
  drawShelf();
}

function makeDraggable(name, win) {
  const handle = win.querySelector("[data-drag]");
  handle.addEventListener("pointerdown", (event) => {
    if (!floats() || event.button || event.target.closest("button")) return;
    const area = stage.getBoundingClientRect();
    const rect = win.getBoundingClientRect();
    const grab = { x: event.clientX - rect.x + area.x, y: event.clientY - rect.y + area.y };
    handle.setPointerCapture(event.pointerId);
    const move = (e) => put(name, e.clientX - grab.x, e.clientY - grab.y);
    handle.addEventListener("pointermove", move);
    handle.addEventListener("lostpointercapture", () => handle.removeEventListener("pointermove", move), { once: true });
  });
}
