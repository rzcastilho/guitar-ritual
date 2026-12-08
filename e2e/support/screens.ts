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

// The five screens the visual-foundations specs (010) cover.
export const FOUNDATION_SCREENS = [
  { name: "sign-in", path: "/" },
  { name: "plan", path: "/plan" },
  { name: "practice", path: "/practice" },
  { name: "exercises", path: "/exercises" },
  { name: "exercise editor", path: "/exercises/new" },
] as const;

// Viewport widths (px) every foundation spec sweeps.
export const FOUNDATION_WIDTHS = [320, 375, 768, 1024, 1440, 1920] as const;
