import { readFileSync } from "node:fs";
import { join } from "node:path";
import type { Page } from "@playwright/test";

export const IFRAME_API = "https://www.youtube.com/iframe_api";

const FAKE_API = readFileSync(join(__dirname, "fake_youtube_iframe_api.js"), "utf8");

/** Answers the platform script with the fake player (research R-15). */
export async function installFakePlayer(page: Page) {
  await page.route(IFRAME_API, (route) =>
    route.fulfill({ status: 200, contentType: "text/javascript", body: FAKE_API }),
  );
}

/** The platform script cannot be reached at all. */
export async function installBlockedPlayer(page: Page) {
  await page.route(IFRAME_API, (route) => route.abort());
}

/** The platform script never answers. */
export async function installHangingPlayer(page: Page) {
  await page.route(IFRAME_API, () => undefined);
}

/** Counts requests to the platform script (to prove none happen when not needed). */
export function countPlatformRequests(page: Page): () => number {
  let count = 0;
  page.on("request", (request) => {
    if (request.url() === IFRAME_API) count += 1;
  });
  return () => count;
}

/** Position of the (single) fake player, in seconds. */
export async function playerPosition(page: Page): Promise<number> {
  return page.evaluate(() => {
    const players = (window as unknown as { __fakePlayers?: { getCurrentTime(): number }[] }).__fakePlayers ?? [];
    return players.length ? players[players.length - 1].getCurrentTime() : -1;
  });
}

/** Requests that reach the app server's own routes (the player must cause none). */
export function appRequests(page: Page): string[] {
  const seen: string[] = [];
  page.on("request", (request) => {
    const url = new URL(request.url());
    if (url.origin === "https://localhost:4443" && !url.pathname.startsWith("/live") && request.method() === "POST") {
      seen.push(`${request.method()} ${url.pathname}`);
    }
  });
  return seen;
}
