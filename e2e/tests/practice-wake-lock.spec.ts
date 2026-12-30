import { test, expect, type Page } from "@playwright/test";
import { openPractice, seedPlan, setVisibility, signInFresh } from "../support/practice";

// 064 US3 (SC-005, SC-006): the screen stays on from the first started block until the summary
// or leaving /practice; a missing or refusing wake lock changes nothing on screen.

test.use({ timezoneId: "UTC" });

type Probe = { requests: number; released: number; active: number };

/** A fake `navigator.wakeLock` that counts requests and releases; `refuse` makes it reject. */
async function fakeWakeLock(page: Page, refuse = false) {
  await page.addInitScript((reject) => {
    const probe = { requests: 0, released: 0, active: 0 };
    (window as unknown as { __wake: typeof probe }).__wake = probe;
    Object.defineProperty(navigator, "wakeLock", {
      configurable: true,
      value: {
        request: async (type: string) => {
          if (type !== "screen") throw new Error("unexpected type");
          probe.requests += 1;
          if (reject) throw new DOMException("refused", "NotAllowedError");
          const target = new EventTarget();
          let live = true;
          probe.active += 1;
          const release = async () => {
            if (!live) return;
            live = false;
            probe.active -= 1;
            probe.released += 1;
            target.dispatchEvent(new Event("release"));
          };
          // The device may drop the lock on its own (a hidden page); the test triggers it here.
          (window as unknown as { __dropLock: () => Promise<void> }).__dropLock = release;
          return Object.assign(target, { release });
        },
      },
    });
  }, refuse);
}

const probe = (page: Page) => page.evaluate(() => ({ ...(window as unknown as { __wake: Probe }).__wake }));

async function seedToday(page: Page, count = 2) {
  const weekday = ((new Date().getUTCDay() + 6) % 7) + 1;
  await seedPlan(page, [{ day: weekday, count, duration_minutes: 5 }]);
}

test("requested when the timer starts, held while paused, released on the summary", async ({ page }) => {
  await fakeWakeLock(page);
  await signInFresh(page);
  await seedToday(page, 1);
  await openPractice(page);
  expect((await probe(page)).requests).toBe(0);

  await page.locator("#practice-start").click();
  await expect.poll(async () => (await probe(page)).active).toBe(1);

  await page.locator("#practice-pause").click();
  await expect(page.locator("#practice-start")).toBeVisible();
  expect(await probe(page)).toMatchObject({ requests: 1, active: 1 });

  await page.locator("#practice-complete").click();
  await expect(page.locator("#practice-engine")).toHaveAttribute("data-view", "summary");
  await expect.poll(async () => (await probe(page)).active).toBe(0);
});

test("not requested on page load or on /plan", async ({ page }) => {
  await fakeWakeLock(page);
  await signInFresh(page);
  await seedToday(page);
  await page.goto("/plan");
  expect((await probe(page)).requests).toBe(0);
  await openPractice(page);
  expect((await probe(page)).requests).toBe(0);
});

test("requested again when the page becomes visible after the device dropped the lock", async ({ page }) => {
  await fakeWakeLock(page);
  await signInFresh(page);
  await seedToday(page);
  await openPractice(page);
  await page.locator("#practice-start").click();
  await expect.poll(async () => (await probe(page)).active).toBe(1);

  // The device releases the lock when the page is hidden; coming back asks for it again.
  await setVisibility(page, "hidden");
  await page.evaluate(() => (window as unknown as { __dropLock: () => Promise<void> }).__dropLock());
  expect((await probe(page)).active).toBe(0);
  await setVisibility(page, "visible");
  await expect.poll(async () => (await probe(page)).active).toBe(1);
  expect((await probe(page)).requests).toBe(2);

  // Visible again with a live lock: no duplicate request.
  await setVisibility(page, "visible");
  expect((await probe(page)).requests).toBe(2);
});

test("released on leaving /practice", async ({ page }) => {
  await fakeWakeLock(page);
  await signInFresh(page);
  await seedToday(page);
  await openPractice(page);
  await page.locator("#practice-start").click();
  await expect.poll(async () => (await probe(page)).active).toBe(1);

  const link = page.locator('a[href="/plan"]').first();
  await link.click();
  await expect(page).toHaveURL(/\/plan/);
  await expect.poll(async () => (await probe(page)).active).toBe(0);
});

test("a refusing wake lock leaves practice untouched", async ({ page }) => {
  await fakeWakeLock(page, true);
  const errors: string[] = [];
  page.on("pageerror", (error) => errors.push(error.message));
  await signInFresh(page);
  await seedToday(page);
  await openPractice(page);
  await page.locator("#practice-start").click();
  await expect.poll(async () => (await probe(page)).requests).toBeGreaterThan(0);

  await expect(page.locator("#practice-pause")).toBeEnabled();
  await expect(page.locator("#practice-alert")).toHaveText("");
  expect(errors).toEqual([]);
  await page.locator("#practice-pause").click();
  await expect(page.locator("#practice-start")).toBeEnabled();
});
