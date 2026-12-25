// Which of the page's four layouts is showing:
//
//   wide    a desktop that fills the screen, with floating windows
//   tablet  the same, with the menu beside the chat
//   phone   one screen; a window opens as a sheet above the dock
//   page    a plain page that scrolls, for very short or zoomed-in windows
//
// The first three are "fit": the page itself never scrolls. The script in
// index.html makes the first guess with the same queries.

const FITS = matchMedia(
  "(min-width: 1000px) and (min-height: 540px), (min-width: 720px) and (min-height: 860px), (max-width: 719.98px) and (min-height: 600px)",
);
const WIDE = matchMedia("(min-width: 1000px)");
const PHONE = matchMedia("(max-width: 719.98px)");
const listeners = [];
let current = "";

export const layout = () => current;
export const onLayout = (listener) => listeners.push(listener);

export function setupLayout() {
  let queued = 0;
  const later = () => {
    cancelAnimationFrame(queued);
    queued = requestAnimationFrame(update);
  };
  update();
  addEventListener("resize", later);
  document.fonts.ready.then(update);
}

function update() {
  const root = document.documentElement;
  root.classList.toggle("fit", FITS.matches);
  if (FITS.matches && spills()) root.classList.remove("fit"); // large text, for example
  const next = !root.classList.contains("fit") ? "page" : WIDE.matches ? "wide" : PHONE.matches ? "phone" : "tablet";
  const changed = next !== current;
  current = next;
  root.dataset.layout = next;
  for (const listener of listeners) listener(changed);
}

// Does anything on the first screen run into the dock or get cut off?
function spills() {
  const floor = document.querySelector("[data-shelf] nav").getBoundingClientRect().top + 1;
  const parts = [".copy", ".coffee", "#you", ".menu"].map((selector) => document.querySelector(selector));
  const menu = parts[3];
  if (!WIDE.matches && menu.scrollHeight > menu.clientHeight + 2) return true;
  if (WIDE.matches) parts.pop();
  return parts.some((part) => (part.lastElementChild ?? part).getBoundingClientRect().bottom > floor);
}
