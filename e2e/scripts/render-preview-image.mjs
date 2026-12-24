// Renders the link-preview image (1200x630 PNG) shown when a Fretmonk page is shared:
// the app icon and the "Fretmonk" wordmark on the dark page background.
//
//   node e2e/scripts/render-preview-image.mjs
//
// Output: priv/static/images/og-image.png (committed; rerun only when the brand changes).
import { createRequire } from "node:module";
import { readFileSync, writeFileSync } from "node:fs";
import { dirname, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const here = dirname(fileURLToPath(import.meta.url));
const root = resolve(here, "../..");
const require = createRequire(resolve(here, "../package.json"));
const { chromium } = require("@playwright/test");

const WIDTH = 1200;
const HEIGHT = 630;
const BACKGROUND = "#14151c"; // --fm-color-bg-page
const TEXT = "#ececf4"; // --fm-color-text-primary
const ACCENT = "#a5a8ff"; // --fm-color-accent-default

// The icon's dark-theme colours, fixed (the headless page has no colour-scheme query).
const icon = readFileSync(resolve(root, "priv/static/images/icon.svg"), "utf8")
  .replace(/<style>[\s\S]*?<\/style>/, "")
  .replace('class="outline"', `stroke="${TEXT}"`)
  .replace('class="dot"', `fill="${ACCENT}"`)
  .replace(/width="64" height="64"/, 'width="220" height="220"');

const html = `<!doctype html>
<html>
  <head>
    <style>
      html, body { margin: 0; width: ${WIDTH}px; height: ${HEIGHT}px; background: ${BACKGROUND}; }
      body {
        display: flex; align-items: center; justify-content: center; gap: 48px;
        font-family: "Space Grotesk", "Inter", system-ui, sans-serif;
      }
      .word { color: ${TEXT}; font-size: 156px; font-weight: 700; letter-spacing: -2px; }
    </style>
  </head>
  <body>${icon}<span class="word">Fretmonk</span></body>
</html>`;

const browser = await chromium.launch();
try {
  const page = await browser.newPage({ viewport: { width: WIDTH, height: HEIGHT } });
  await page.setContent(html);
  const png = await page.screenshot({ type: "png", clip: { x: 0, y: 0, width: WIDTH, height: HEIGHT } });
  writeFileSync(resolve(root, "priv/static/images/og-image.png"), png);
} finally {
  await browser.close();
}
