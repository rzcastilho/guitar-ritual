// Renders priv/static/images/icon.svg (light scheme) at 16 and 32 pixels with the Playwright
// Chromium and writes a PNG-in-ICO to priv/static/favicon.ico (contracts/static-assets.md § 4).
// Run from the repository root: node scripts/favicon.mjs
import { readFileSync, writeFileSync } from "node:fs";
import { createRequire } from "node:module";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const root = join(dirname(fileURLToPath(import.meta.url)), "..");
const { chromium } = createRequire(join(root, "e2e", "package.json"))("@playwright/test");

const svg = readFileSync(join(root, "priv/static/images/icon.svg"), "utf8");
const sizes = [16, 32];

const browser = await chromium.launch();
const context = await browser.newContext({ colorScheme: "light", deviceScaleFactor: 1 });
const page = await context.newPage();

const images = [];
for (const size of sizes) {
  await page.setViewportSize({ width: size, height: size });
  await page.setContent(
    `<style>html,body{margin:0;background:transparent}svg{display:block;width:${size}px;height:${size}px}</style>${svg}`,
  );
  images.push(await page.screenshot({ omitBackground: true, type: "png" }));
}
await browser.close();

// ICONDIR (6 bytes) + one ICONDIRENTRY (16 bytes) per image, then the PNG payloads.
const header = Buffer.alloc(6);
header.writeUInt16LE(1, 2); // type: icon
header.writeUInt16LE(images.length, 4);

let offset = header.length + 16 * images.length;
const entries = images.map((png, i) => {
  const entry = Buffer.alloc(16);
  entry.writeUInt8(sizes[i], 0); // width
  entry.writeUInt8(sizes[i], 1); // height
  entry.writeUInt16LE(1, 4); // color planes
  entry.writeUInt16LE(32, 6); // bits per pixel
  entry.writeUInt32LE(png.length, 8);
  entry.writeUInt32LE(offset, 12);
  offset += png.length;
  return entry;
});

writeFileSync(join(root, "priv/static/favicon.ico"), Buffer.concat([header, ...entries, ...images]));
console.log(`favicon.ico written (${sizes.join(", ")} px)`);
