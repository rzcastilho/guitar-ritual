import type { APIRequestContext } from "@playwright/test";

// Every screen the baseline accessibility rules apply to (FR-013, FR-015).
// `/__test__/boom` always raises, so it is the 500 page (test routes are compiled into e2e builds).
export const SCREENS = ["/", "/sign-in", "/terms", "/privacy", "/plan", "/plans", "/practice", "/exercises", "/exercises/new", "/account/export", "/account/delete", "/offline", "/this-path-does-not-exist", "/__test__/boom"];

// Pages without a signed-in user, which follow the system color scheme (011 FR-008).
export const SIGNED_OUT_SCREENS = [
  { name: "landing", path: "/" },
  { name: "sign-in", path: "/sign-in" },
  { name: "terms", path: "/terms" },
  { name: "privacy", path: "/privacy" },
  { name: "404", path: "/this-path-does-not-exist" },
  { name: "500", path: "/__test__/boom" },
  { name: "offline", path: "/offline" },
] as const;

// Classes of the old stylesheet; none may remain on a public page (013 R-10).
export const LEGACY_CLASSES = ["container", "provisional-notice", "legal-links", "sign-in-notice", "sign-in-notice-title"] as const;

// Screens behind the sign-in gate (FR-001).
export const isGated = (path: string) => ["/plan", "/plans", "/practice", "/exercises", "/exercises/new", "/account/export", "/account/delete"].includes(path);

// `/offline` is added by the offline story; until it is served its entry is skipped, not failed.
export async function isServed(request: APIRequestContext, path: string): Promise<boolean> {
  if (path !== "/offline") return true;
  const response = await request.get(path, { ignoreHTTPSErrors: true });
  return response.status() === 200;
}

// The five screens the visual-foundations specs (010) cover.
export const FOUNDATION_SCREENS = [
  { name: "sign-in", path: "/sign-in" },
  { name: "plan", path: "/plan" },
  { name: "practice", path: "/practice" },
  { name: "exercises", path: "/exercises" },
  { name: "exercise editor", path: "/exercises/new" },
] as const;

// Viewport widths (px) every foundation spec sweeps.
export const FOUNDATION_WIDTHS = [320, 375, 768, 1024, 1440, 1920] as const;
