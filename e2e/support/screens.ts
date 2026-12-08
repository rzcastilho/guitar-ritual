import type { APIRequestContext } from "@playwright/test";

// Every screen the baseline accessibility rules apply to (FR-013, FR-015).
export const SCREENS = ["/", "/terms", "/privacy", "/plan", "/practice", "/exercises", "/exercises/new", "/offline", "/this-path-does-not-exist"];

// Screens behind the sign-in gate (FR-001).
export const isGated = (path: string) => ["/plan", "/practice", "/exercises", "/exercises/new"].includes(path);

// `/offline` is added by the offline story; until it is served its entry is skipped, not failed.
export async function isServed(request: APIRequestContext, path: string): Promise<boolean> {
  if (path !== "/offline") return true;
  const response = await request.get(path, { ignoreHTTPSErrors: true });
  return response.status() === 200;
}
