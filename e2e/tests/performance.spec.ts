import { test, expect } from "@playwright/test";
import { mkdirSync, writeFileSync } from "node:fs";
import { execSync } from "node:child_process";
import { signIn } from "../support/auth";

// SC-009: sign-in and each placeholder are usable in under 2000 ms against the production build.
const BUDGET_MS = 2000;
const SCREENS = ["/", "/plan", "/practice", "/exercises"];

test("sign-in and each placeholder are usable in under 2 s", async ({ browser }) => {
  const context = await browser.newContext();
  const timings: Record<string, number> = {};
  let signedIn = false;

  for (const path of SCREENS) {
    // Sign in (untimed) once the sign-in screen is measured; the gated screens need it.
    if (path !== "/" && !signedIn) {
      const auth = await context.newPage();
      await signIn(auth);
      await auth.close();
      signedIn = true;
    }
    const page = await context.newPage();
    const started = Date.now();
    await page.goto(path, { waitUntil: "load" });
    await page.locator("h1").first().waitFor({ state: "visible" });
    await page.locator("main a, main button, a[href]").first().waitFor({ state: "visible" });
    timings[path] = Date.now() - started;
    await page.close();
  }
  await context.close();

  let build = "unknown";
  try {
    build = execSync("git rev-parse --short HEAD", { encoding: "utf8" }).trim();
  } catch {
    // keep "unknown" outside a git checkout
  }

  const outcome = Object.values(timings).every((ms) => ms < BUDGET_MS) ? "pass" : "fail";
  mkdirSync("results", { recursive: true });
  writeFileSync(
    "results/performance.json",
    JSON.stringify({ date: new Date().toISOString(), build, budgetMs: BUDGET_MS, perScreen: timings, outcome }, null, 2),
  );

  for (const [path, ms] of Object.entries(timings)) {
    expect(ms, `${path} time-to-usable`).toBeLessThan(BUDGET_MS);
  }
});
