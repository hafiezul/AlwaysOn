// AlwaysOn's page: the playable desktop (desktop.js), the download link from
// /download, the latest version and star count, and the anonymous visit
// counts. Nothing is stored in the browser, and the page reads fine without
// any of this.
import { setupDesktop } from "./desktop.js";

const $ = (selector) => document.querySelector(selector);

// One random ID per page load, so a visit's events share a PostHog session
const visit = uuidv7();

track("$pageview");
document.addEventListener("click", (event) => {
  const link = event.target.closest?.("[data-outbound]");
  if (link) track("outbound_click", link.dataset.outbound);
});

if (location.hash === "#download") startDownload();
setupDesktop();
setupHelp();
loadLatest();

// /download sends browsers here, so the download starts the way it does from
// the button. GitHub serves the DMG as an attachment, so the page stays put.
function startDownload() {
  const link = document.createElement("a");
  link.href = "/download/dmg";
  document.body.append(link);
  link.click();
  link.remove();
  const meta = $("[data-version]");
  meta.dataset.started = "true";
  meta.textContent = "Your download has started";
  // The fonts change the layout above this section, so land on it once they're in
  document.fonts.ready.then(() => $("#download").scrollIntoView());
  history.replaceState(null, "", location.pathname); // a reload shouldn't download again
}

// Help shows one topic at a time beside its list
function setupHelp() {
  const help = $("[data-help]");
  const buttons = [...help.querySelectorAll("[data-topic]")];
  const show = (name) => {
    for (const button of buttons) {
      const current = button.dataset.topic === name;
      button.setAttribute("aria-pressed", String(current));
      $("#t-" + button.dataset.topic).classList.toggle("current", current);
    }
  };
  for (const button of buttons) button.addEventListener("click", () => show(button.dataset.topic));
  show("how");
}

// Latest version and star count, from the Worker -------------------------------

async function loadLatest() {
  try {
    const response = await fetch("/latest.json");
    if (!response.ok) return;
    const { version, stars } = await response.json();
    const meta = $("[data-version]");
    if (version && !meta.dataset.started) meta.textContent = `Version ${version}, a DMG from GitHub Releases`;
    if (stars > 0) $("[data-stars]").textContent = `(${stars.toLocaleString()})`;
  } catch {}
}

// Visit counts: anonymous events. src/worker.js explains what is sent on;
// nothing is stored in the browser.

function track(event, name) {
  try {
    navigator.sendBeacon?.(
      "/e",
      JSON.stringify({
        event,
        name,
        session: visit,
        url: location.href,
        referrer: document.referrer,
        width: window.innerWidth,
        height: window.innerHeight,
      }),
    );
  } catch {}
}

function uuidv7() {
  const bytes = crypto.getRandomValues(new Uint8Array(16));
  const time = Date.now();
  for (let index = 0; index < 6; index += 1) bytes[index] = Math.floor(time / 2 ** (8 * (5 - index))) % 256;
  bytes[6] = (bytes[6] & 0x0f) | 0x70;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  const hex = [...bytes].map((byte) => byte.toString(16).padStart(2, "0")).join("");
  return `${hex.slice(0, 8)}-${hex.slice(8, 12)}-${hex.slice(12, 16)}-${hex.slice(16, 20)}-${hex.slice(20)}`;
}
