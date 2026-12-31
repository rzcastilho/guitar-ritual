import { test as base } from "@playwright/test";

// 066: the sign-in limits count requests per "place" (the client address), and every e2e browser
// shares 127.0.0.1. The server reads `x-e2e-client-ip` (CLIENT_IP_HEADER in scripts/e2e/start_prod.sh),
// so each test gets its own place and one spec never spends another's twenty requests per hour.

/** A client address in the benchmarking range (RFC 2544), new on every call. */
export function freshPlace(): string {
  const octet = () => Math.floor(Math.random() * 254) + 1;
  return `198.18.${octet()}.${octet()}`;
}

/** Headers that give a browser context its own place. */
export function placeHeaders(place: string = freshPlace()): Record<string, string> {
  return { "x-e2e-client-ip": place };
}

/** `test` whose contexts (and `page`) each come from a fresh place. */
export const test = base.extend({
  extraHTTPHeaders: async ({}, use) => {
    await use(placeHeaders());
  },
});
