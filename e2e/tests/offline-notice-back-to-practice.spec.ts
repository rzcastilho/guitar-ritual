import { test, expect, type Page } from "@playwright/test";
import { keepPlanOnDevice, todayWeekday } from "../support/practice";

// 065 US5: the other offline screens show the notice with the way back to today's practice when a
// kept plan covers today; without one there is no link (FR-014, FR-015, FR-030).

test.use({ timezoneId: "America/Sao_Paulo" });

const PLAN = () => [{ day: todayWeekday(), count: 1, duration_minutes: 5 }];
const OTHER_PATHS = ["/plan", "/"];

/** Moves the kept week two weeks ahead, so that today lies outside of it. */
async function shiftKeptWeek(page: Page) {
  await page.evaluate(
    () =>
      new Promise<void>((resolve, reject) => {
        const open = indexedDB.open("guitar-ritual");
        open.onerror = () => reject(open.error);
        open.onsuccess = () => {
          const db = open.result;
          const store = db.transaction("kept_weeks", "readwrite").objectStore("kept_weeks");
          const all = store.getAll();
          all.onsuccess = () => {
            const move = (iso: string) => new Date(Date.parse(`${iso}T12:00:00Z`) + 14 * 86_400_000).toISOString().slice(0, 10);
            for (const week of all.result) {
              week.week_start = move(week.week_start);
              week.week_end = move(week.week_end);
              for (const day of week.days) day.date = move(day.date);
              store.put(week, week.owner_id);
            }
            store.transaction.oncomplete = () => {
              db.close();
              resolve();
            };
          };
        };
      }),
  );
}

test("a kept plan offers the way back from the other screens, and the link opens the practice", async ({ page, context }) => {
  await keepPlanOnDevice(page, PLAN());
  await context.setOffline(true);

  for (const path of OTHER_PATHS) {
    await page.goto(path);
    await expect(page.locator("#offline-notice")).toBeVisible();
    const back = page.locator("#offline-notice-back-to-practice");
    await expect(back).toBeVisible();
    await expect(back).toHaveAttribute("href", "/practice");
    await expect(page.locator("#try-again")).toBeVisible();
  }

  await page.locator("#offline-notice-back-to-practice").click();
  await expect(page.locator("#practice-offline-root")).toHaveAttribute("data-view", "session");
  await expect(page.locator("#offline-notice")).toBeHidden();
});

test("on /practice itself the offline practice opens, not the notice with the link", async ({ page, context }) => {
  await keepPlanOnDevice(page, PLAN());
  await context.setOffline(true);
  await page.goto("/practice");

  await expect(page.locator("#practice-offline-root")).toHaveAttribute("data-view", "session");
  await expect(page.locator("#offline-notice-back-to-practice")).toBeHidden();
});

test("the way back is the page's only accent fill; Try again turns into a text link", async ({ page, context }) => {
  await keepPlanOnDevice(page, PLAN());
  await context.setOffline(true);
  await page.goto("/plan");

  const fill = (selector: string) =>
    page.locator(selector).evaluate((node) => getComputedStyle(node).backgroundColor);
  await expect(page.locator("#offline-notice-back-to-practice")).toBeVisible();
  expect(await fill("#try-again")).toBe("rgba(0, 0, 0, 0)");
  expect(await fill("#offline-notice-back-to-practice")).not.toBe("rgba(0, 0, 0, 0)");
});

test("with no kept plan there is no link", async ({ page, context }) => {
  await keepPlanOnDevice(page, PLAN());
  await page.evaluate(
    () =>
      new Promise<void>((resolve) => {
        const open = indexedDB.open("guitar-ritual");
        open.onsuccess = () => {
          const tx = open.result.transaction("kept_weeks", "readwrite");
          tx.objectStore("kept_weeks").clear();
          tx.oncomplete = () => resolve();
        };
      }),
  );
  await context.setOffline(true);
  await page.goto("/plan");

  await expect(page.locator("#offline-notice")).toBeVisible();
  await expect(page.locator("#offline-notice-back-to-practice")).toBeHidden();
  await expect(page.locator("#try-again")).toBeVisible();
});

test("after sign-out there is no link", async ({ page, context }) => {
  await keepPlanOnDevice(page, PLAN());
  await page.goto("/plan");
  await page.locator("#account-menu-trigger").click();
  await page.locator("#sign-out").click();
  await expect(page).toHaveURL(/\/sign-in$/);

  await context.setOffline(true);
  await page.goto("/plan");
  await expect(page.locator("#offline-notice")).toBeVisible();
  await expect(page.locator("#offline-notice-back-to-practice")).toBeHidden();
});

test("a kept week that does not cover today gives no link", async ({ page, context }) => {
  await keepPlanOnDevice(page, PLAN());
  await shiftKeptWeek(page);
  await context.setOffline(true);
  await page.goto("/plan");

  await expect(page.locator("#offline-notice")).toBeVisible();
  await expect(page.locator("#offline-notice-back-to-practice")).toBeHidden();
});
