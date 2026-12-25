# AlwaysOn site

The landing page, served by a Cloudflare Worker with static assets. It fits in the Workers Free plan.

- `public/` holds the page (`index.html`), its styles (`styles.css`), the 404 page, the share image (`og.png`), and `fonts/` (Gabarito, under the SIL Open Font License, licence beside it). Text inside windows uses the system's UI font.
- The page is a Mac desktop that works, and everything on it is a window. In `client/`:
  - `mac.js` is a small model of the Mac and of AlwaysOn's sessions, and `desktop.js` draws it into the menu, chat, and demo windows.
  - `windows.js` opens, places, stacks, moves, and closes windows. Each has its own address, such as `/#how-it-works`. However many are open, they add one history entry, so Back closes the latest and the next Back leaves.
  - `layout.js` picks one of four layouts. On `wide`, `tablet`, and `phone` the page fills the screen and never scrolls; on a phone, windows are sheets above the dock. When that wouldn't fit (a very short window, 200% zoom), the `page` layout is a plain page that scrolls. The first guess is made by a script in `index.html` with the same media queries, so change both.
  - `main.js` has the rest: downloads, version, stars, and visit counts. Every download button also opens the install window.
- One second in the demo is one minute, 60 times faster than the app, and the page says so. The demo's chat app shows Away after five idle minutes. The visitor's pointer, keys, and touches count as input to the demo Mac, unless they press **Get coffee** or drag the time slider in Work hours.
- The strings in the menu follow the app's own (`AlwaysOn/Sources/Views/Menu*`). Update both when the app's menu changes.
- Colour carries meaning: green always means Available and amber always means Away, down to the sun in the wallpaper. The dot also gets clock hands when Away. Light and dark follow the system, including the screenshots.
- Without JavaScript, the windows are laid out as a page and the menu is a screenshot. With reduced motion, nothing animates.
- `build.mjs` copies `public/`, the app icon, and the README's screenshots (`../screenshots`, light and dark) into `dist/` and bundles `client/main.js` with esbuild. `node build.mjs --watch` rebuilds on every save, which `npm run dev` uses.
- `src/worker.js` serves `dist/` and adds these routes. They're listed under `run_worker_first` in `wrangler.jsonc`; without that, a browser that navigates to one gets the 404 page and the Worker never runs.
  - `/download` sends browsers to `/#download`, where the page opens the install window and starts the download. Other clients, such as curl, are redirected to the DMG.
  - `/download/dmg` redirects to the newest DMG, or to the Releases page if the appcast can't be read.
  - `/latest.json` returns `{ "version", "dmg", "stars" }` for the page. The star count comes from the GitHub API and is cached for 30 minutes; if GitHub refuses, the last known count is used. Set a `GITHUB_TOKEN` secret if lookups fail often.
  - `/e` takes the page's visit counts and passes them to PostHog.
  - `/appcast.xml` is the app's update feed (`SUFeedURL`). It counts the check and redirects to the appcast on the latest GitHub release. See [Update checks](#update-checks).

## Visit counts

The page reports a `$pageview` when it loads and `outbound_click` for the download button and links to GitHub and Buy Me a Coffee. The Worker adds `download_started` when the DMG is requested. They go to the same PostHog project as the app's opt-in statistics, with `$lib` set to `alwayson-site`, so PostHog's Web analytics page shows visitors, page views, referrers, and countries.

Nothing is stored in the browser. Visitors are counted by a hash of their address and browser that changes every day, so PostHog never receives the address and can't follow anyone from one day to the next. Requests from bots and from `localhost` aren't counted.

- To make the hash impossible to reverse by guessing addresses, set a secret: `npx wrangler secret put ANALYTICS_SALT`.
- To turn the counts off, remove `POSTHOG_KEY` from `wrangler.jsonc`.

## Update checks

Release builds from 1.16.0 on read their Sparkle feed from `/appcast.xml`, about once a day. Sparkle adds `v` (the app version), `os` (macOS major.minor) and `arch` (`arm64` or `x86_64`) to the URL. The Worker sends an `update_check` event with those three, the country, and `$lib` set to `alwayson-updater`, under the same daily-changing hash as the page's visits. A request without all three in the expected shape is still redirected but not counted. Every request is redirected to GitHub, so a PostHog outage never blocks updates. The route must stay deployed: an app that can't reach it can't find updates.

Because the hash changes daily and Macs on one network running one version share it, unique users undercount. To estimate active installs for a day, count `update_check` events rather than unique users.

## Develop

```bash
cd site
npm install
npm run dev        # http://localhost:8787
```

## Deploy

```bash
npx wrangler login # once
npm run deploy
```

Pushes to `main` that touch the site, the screenshots, or the app icon deploy through `.github/workflows/site.yml`. It needs two repository secrets:

- `CLOUDFLARE_API_TOKEN`: an API token made from the **Edit Cloudflare Workers** template.
- `CLOUDFLARE_ACCOUNT_ID`: the account ID shown on the Workers & Pages overview.

The Worker deploys to `alwayson.<your-subdomain>.workers.dev`. To use your own domain, add it under the Worker's **Settings > Domains & Routes**.
