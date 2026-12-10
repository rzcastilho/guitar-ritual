import { test, expect } from "@playwright/test";
import { openConsent, fillConsent, signIn } from "../support/auth";

// US2: restricted areas and return to the intended screen.

for (const path of ["/plan", "/practice", "/exercises"]) {
  test(`US2-1: signed out, ${path} goes to sign-in with the restricted notice`, async ({ page }) => {
    await page.goto(path);

    await expect(page).toHaveURL(new RegExp(`^[^?]*/sign-in\\?return_to=${encodeURIComponent(path)}$`));
    await expect(page.locator("#notice-restricted")).toBeVisible();
    await expect(page.locator("#google-sign-in")).toBeVisible();
  });
}

test("US2-2: signing in returns to the screen that was asked for", async ({ page }) => {
  await page.goto("/practice");
  const notice = page.locator('[role="status"] #notice-restricted');
  await expect(notice).toBeVisible();
  await expect(notice.locator(".notice-title")).toHaveCSS("font-weight", "600");

  const [popup] = await Promise.all([page.waitForEvent("popup"), page.locator("#google-sign-in").click()]);
  await fillConsent(popup, { sub: "e2e-return" });
  await popup.locator("#sim-continue").click();

  await expect(page).toHaveURL(/\/practice$/);
});

test("US2-3: a signed-out visitor can still read the public pages", async ({ page }) => {
  for (const path of ["/terms", "/privacy"]) {
    await page.goto(path);
    await expect(page).toHaveURL(new RegExp(`${path}$`));
    await expect(page.locator("main h1")).toBeVisible();
  }
});

test("US2: malicious return_to values fall back to the Plan", async ({ page }) => {
  for (const bad of ["//evil.example", "https://evil.example/x", "/\\evil.example", "javascript:alert(1)", "/sign-out", "/auth/google"]) {
    await page.goto(`/sign-in?return_to=${encodeURIComponent(bad)}`);
    const popup = await openConsent(page, `/sign-in?return_to=${encodeURIComponent(bad)}`);
    await fillConsent(popup, { sub: "e2e-malicious" });
    await popup.locator("#sim-continue").click();
    await expect(page).toHaveURL(/\/plan$/);
    // Leave the Plan first: signed out, its live socket would redirect to sign-in and race the
    // next navigation.
    await page.goto("about:blank");
    await page.context().clearCookies();
  }
});

test("US2-4: signing in directly lands on the Plan", async ({ page }) => {
  await signIn(page, { sub: "e2e-direct" });
});

test("US2-5: a signed-in visitor opening the sign-in address goes to the Plan", async ({ page }) => {
  await signIn(page, { sub: "e2e-signed-in-root" });
  await page.goto("/");
  await expect(page).toHaveURL(/\/plan$/);
});
