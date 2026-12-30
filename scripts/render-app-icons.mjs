// Rasterizes docs/system-design/brand/symbol-dark.svg onto the dark color.bg.page square and writes
// the install icons under priv/static/images/app/ (research R-03, data-model.md App manifest.icons).
// The PNGs are committed; the build does not run this script.
// Run from the repository root: node scripts/render-app-icons.mjs
import { mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { createRequire } from "node:module";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const root = join(dirname(fileURLToPath(import.meta.url)), "..");
const { chromium } = createRequire(join(root, "e2e", "package.json"))("@playwright/test");

const background = JSON.parse(
  readFileSync(join(root, "docs/system-design/tokens.json"), "utf8"),
).color.bg.page.$value;
const svg = readFileSync(join(root, "docs/system-design/brand/symbol-dark.svg"), "utf8");

// `scale` is the symbol's square side as a share of the icon. The maskable icon keeps the symbol
// inside the central 80 % circle (side * sqrt(2) <= 0.8 * size, so side <= 0.565); the others
// leave a plain margin.
const icons = [
  { file: "icon-192.png", size: 192, scale: 0.7 },
  { file: "icon-512.png", size: 512, scale: 0.7 },
  { file: "icon-maskable-512.png", size: 512, scale: 0.56 },
  { file: "apple-touch-icon-180.png", size: 180, scale: 0.7 },
];

const outDir = join(root, "priv/static/images/app");
mkdirSync(outDir, { recursive: true });

const browser = await chromium.launch();
const page = await (await browser.newContext({ deviceScaleFactor: 1 })).newPage();

for (const { file, size, scale } of icons) {
  const side = Math.round(size * scale);
  await page.setViewportSize({ width: size, height: size });
  await page.setContent(
    `<style>html,body{margin:0;width:${size}px;height:${size}px;background:${background};` +
      `display:flex;align-items:center;justify-content:center}` +
      `svg{display:block;width:${side}px;height:${side}px}</style>${svg}`,
  );
  writeFileSync(join(outDir, file), await page.screenshot({ type: "png" }));
  console.log(`${file} written (${size}x${size})`);
}
await browser.close();
