import { test, expect, type BrowserContext, type Page } from "@playwright/test";
import { ageSession, signIn } from "../support/auth";
import { keepPlanOnDevice, seedPlan, sessionsOn, todaySaoPaulo, todayWeekday } from "../support/practice";

// 065 US4: sign-out and shared devices keep the plan private. The warning counts the facts that
// wait, a confirmed sign-out clears the account's data (recorder takes stay), an offline sign-out is
// finished at the server later, and another account never sees the first one's data.

test.use({ timezoneId: "America/Sao_Paulo" });

const PLAN = () => [{ day: todayWeekday(), count: 1, duration_minutes: 5, tools: ["metronome"] }];
const FIFTEEN_DAYS_MINUTES = 15 * 24 * 60;

/** Number of records in `store` of the device database `db`; `-1` when the store does not exist. */
async function count(page: Page, db: string, store: string): Promise<number> {
  return page.evaluate(
    ([name, storeName]) =>
      new Promise<number>((resolve) => {
        const open = indexedDB.open(name!);
        open.onerror = () => resolve(-1);
        open.onsuccess = () => {
          const database = open.result;
          if (!database.objectStoreNames.contains(storeName!)) {
            database.close();
            return resolve(-1);
          }
          const request = database.transaction(storeName!).objectStore(storeName!).count();
          request.onsuccess = () => {
            database.close();
            resolve(request.result);
          };
          request.onerror = () => {
            database.close();
            resolve(-1);
          };
        };
      }),
    [db, store],
  );
}

/** Keeps one recorder take for `ownerId` in its own database (it must survive every sign-out). */
async function keepTake(page: Page, ownerId: string) {
  await page.evaluate(
    (owner) =>
      new Promise<void>((resolve, reject) => {
        const open = indexedDB.open("fretmonk-recordings", 1);
        open.onupgradeneeded = () => {
          const store = open.result.createObjectStore("recordings", { keyPath: "id" });
          store.createIndex("by_owner_exercise", ["owner_id", "exercise_id"]);
        };
        open.onerror = () => reject(open.error);
        open.onsuccess = () => {
          const db = open.result;
          const tx = db.transaction("recordings", "readwrite");
          tx.objectStore("recordings").put({
            id: `take-${owner}`,
            owner_id: owner,
            exercise_id: "x",
            recorded_at: 1,
            duration_ms: 1000,
            mime_type: "audio/webm",
            audio: new Blob(["a"]),
          });
          tx.oncomplete = () => {
            db.close();
            resolve();
          };
        };
      }),
    ownerId,
  );
}

/** The owners of the kept weeks on the device. */
function keptWeekOwners(page: Page): Promise<string[]> {
  return page.evaluate(
    () =>
      new Promise<string[]>((resolve) => {
        const open = indexedDB.open("guitar-ritual");
        open.onsuccess = () => {
          const request = open.result.transaction("kept_weeks").objectStore("kept_weeks").getAllKeys();
          request.onsuccess = () => {
            open.result.close();
            resolve(request.result as string[]);
          };
        };
      }),
  );
}

const ownerOf = (page: Page) => page.locator("body").getAttribute("data-user-id");

/** The server never hears from this device while the route is on, so the facts stay pending. */
async function holdFacts(context: BrowserContext) {
  await context.route("**/practice/facts", (route) => route.abort("failed"));
}

/** Completes today's only block on the live practice page: one fact now waits on the device. */
async function leaveOneFactPending(page: Page, context: BrowserContext) {
  await holdFacts(context);
  page.on("dialog", (dialog) => void dialog.accept());
  await page.locator("#practice-complete").click();
  await expect(page.locator("#practice-engine")).toHaveAttribute("data-view", "summary");
  await expect.poll(() => count(page, "guitar-ritual", "outbox")).toBeGreaterThan(0);
}

async function openMenu(page: Page) {
  await page.locator("#account-menu-trigger").click();
  await expect(page.locator("#account-menu-panel")).toBeVisible();
}

test("the warning counts the facts that wait; Stay signed in changes nothing; Sign out anyway clears the account", async ({ page, context }) => {
  await keepPlanOnDevice(page, PLAN());
  const owner = (await ownerOf(page))!;
  await keepTake(page, owner);
  await leaveOneFactPending(page, context);
  const waiting = await count(page, "guitar-ritual", "outbox");

  await page.goto("/plan");
  await openMenu(page);
  await page.locator("#sign-out").click();
  await expect(page.locator("#sign-out-warning")).toBeVisible();
  await expect(page.locator("#sign-out-warning-text")).toContainText(String(waiting));
  await expect(page.locator("#sign-out")).toBeHidden();
  await expect(page.locator("#sign-out-warning-text")).toBeFocused();
  expect(await count(page, "guitar-ritual", "kept_weeks")).toBe(1);

  // Stay signed in: the button is back with focus and nothing was removed.
  await page.locator("#sign-out-cancel").click();
  await expect(page.locator("#sign-out")).toBeVisible();
  await expect(page.locator("#sign-out")).toBeFocused();
  await expect(page.locator("#sign-out-warning")).toBeHidden();
  expect(await count(page, "guitar-ritual", "kept_weeks")).toBe(1);
  expect(await count(page, "guitar-ritual", "outbox")).toBe(waiting);

  // Sign out anyway: signed out, the account's plan and facts and the owner key are gone.
  await page.locator("#sign-out").click();
  await page.locator("#sign-out-confirm").click();
  await expect(page).toHaveURL(/\/sign-in$/);
  expect(await count(page, "guitar-ritual", "kept_weeks")).toBe(0);
  expect(await count(page, "guitar-ritual", "outbox")).toBe(0);
  expect(await page.evaluate(() => localStorage.getItem("fretmonk-owner"))).toBeNull();
  // Recorder takes are the user's own recordings and stay.
  expect(await count(page, "fretmonk-recordings", "recordings")).toBe(1);
});

test("with nothing waiting the sign-out is one step and still clears the plan", async ({ page }) => {
  await keepPlanOnDevice(page, PLAN());
  await page.goto("/plan");
  await openMenu(page);
  await page.locator("#sign-out").click();
  await expect(page).toHaveURL(/\/sign-in$/);
  await expect(page.locator("#sign-out-warning")).toHaveCount(0);
  expect(await count(page, "guitar-ritual", "kept_weeks")).toBe(0);
});

test("a sign-out made offline is finished at the server when the app is opened online", async ({ page, context }) => {
  await keepPlanOnDevice(page, PLAN());
  await page.goto("/plan");
  await openMenu(page);

  await context.setOffline(true);
  await page.locator("#sign-out").click();

  // The shell shows the signed-out notice, not the plan, and the sign-out is owed.
  await expect(page.locator("#offline-notice")).toBeVisible();
  await expect(page.locator("#practice-offline")).toBeHidden();
  expect(await count(page, "guitar-ritual", "device")).toBe(1);

  await context.setOffline(false);
  await page.goto("/practice");
  await expect(page).toHaveURL(/\/sign-in/);
  await expect(page.locator("#google-sign-in")).toBeVisible();
  await expect.poll(() => count(page, "guitar-ritual", "device")).toBe(0);
});

test("a second account sees nothing of the first one's plan", async ({ page, context }) => {
  await keepPlanOnDevice(page, PLAN());
  await page.goto("/plan");
  await openMenu(page);
  await page.locator("#sign-out").click();
  await expect(page).toHaveURL(/\/sign-in$/);

  await signIn(page, { sub: `offline-second-${Date.now()}`, name: "Second Person", email: `second-${Date.now()}@example.test` });
  const second = (await ownerOf(page))!;
  await page.goto("/plan");

  // The device keeps the second account's week and nothing of the first one's.
  await expect.poll(() => keptWeekOwners(page), { timeout: 15_000 }).toEqual([second]);

  await context.setOffline(true);
  await page.goto("/practice");
  await expect(page.locator("#practice-offline-root")).toBeHidden();
});

test("the first account's held facts are not sent for the second and are sent when the first signs in again", async ({ page, context }) => {
  // Fresh accounts per run: today's practice is stored on the server.
  const run = `${Date.now()}-${Math.random().toString(36).slice(2, 8)}`;
  const first = { sub: `held-first-${run}`, name: "First Person", email: `first-${run}@example.test` };
  const second = { sub: `held-second-${run}`, name: "Second Person", email: `second-${run}@example.test` };

  // The first account does a day's block while the server cannot be reached, then the session expires.
  await signIn(page, first);
  await seedPlan(page, PLAN());
  await page.goto("/practice");
  await expect(page.locator("#practice-engine")).toHaveAttribute("data-view", "session");
  await leaveOneFactPending(page, context);
  await ageSession(page, FIFTEEN_DAYS_MINUTES);
  await context.unroute("**/practice/facts");

  // The second account signs in on the same device: the first one's facts are not sent as theirs.
  await page.goto("/sign-in");
  await signIn(page, second);
  await page.goto("/plan");
  await page.waitForTimeout(2_000);
  expect(await sessionsOn(page, todaySaoPaulo())).toHaveLength(0);
  expect(await count(page, "guitar-ritual", "outbox")).toBeGreaterThan(0);

  // Signing out clears the second account only; the first one's facts are still held.
  await openMenu(page);
  await page.locator("#sign-out").click();
  await expect(page).toHaveURL(/\/sign-in$/);
  expect(await count(page, "guitar-ritual", "outbox")).toBeGreaterThan(0);

  // The first account signs in again: its fact is sent.
  await signIn(page, first);
  await expect.poll(async () => (await sessionsOn(page, todaySaoPaulo())).length, { timeout: 30_000 }).toBe(1);
  await expect.poll(() => count(page, "guitar-ritual", "outbox"), { timeout: 30_000 }).toBe(0);
});
