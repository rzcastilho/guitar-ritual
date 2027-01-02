import { test, expect, type Page } from "@playwright/test";
import { fillConsent, openConsent, signIn } from "../support/auth";
import { seedPlan } from "../support/plans";
import { seedTempoEntries } from "../support/practice";
import { expectNoPageHScroll } from "../support/layout";
import { expectTargetsLargeEnough } from "../support/targets";

// 036 delete my account: the screen behind "Delete account" in the account menu.

type Persona = { sub: string; email: string; name: string };

function persona(): Persona {
  const id = `${Date.now()}-${Math.random().toString(36).slice(2, 8)}`;
  return { sub: `delete-${id}`, email: `delete-${id}@example.com`, name: "Delete Tester" };
}

async function seed(page: Page) {
  await seedPlan(page, [
    { day: 1, count: 2, duration_minutes: 10, notes: "Foco no polegar" },
    { day: 3, count: 1, duration_minutes: 15 },
  ]);
  await seedTempoEntries(page, [{ exercise_name: "Seeded exercise 1", bpm: 80 }]);
  await page.goto("/plan");
}

/** What the signed-in account owns, read from its own export (the same data the deletion erases). */
async function owned(page: Page) {
  return page.evaluate(async () => {
    const token = document.querySelector("meta[name='csrf-token']")!.getAttribute("content")!;
    const response = await fetch("/account/export", { method: "POST", headers: { "x-csrf-token": token }, credentials: "same-origin" });
    if (response.status !== 200) return { status: response.status };
    const doc = await response.json();
    return { status: 200, exercises: doc.exercises.length, plans: doc.plans.length, tempo: doc.tempo_log.length };
  });
}

async function openDelete(page: Page) {
  await page.locator("#account-menu-trigger").click();
  await page.locator("#account-delete-link").click();
  await expect(page.locator("#account-delete-title")).toBeVisible();
  await expect(page.locator(".phx-connected")).toBeVisible();
}

async function deleteWith(page: Page, word: string) {
  await page.locator("#account-delete-confirmation").fill(word);
  await expect(page.locator("#account-delete-submit")).toBeEnabled();
  await page.locator("#account-delete-submit").click();
}

for (const { locale, word, title } of [
  { locale: "en-US", word: "DELETE", title: "Your account was deleted." },
  { locale: "pt-BR", word: "EXCLUIR", title: "Sua conta foi excluída." },
] as const) {
  test.describe(`US1 in ${locale}`, () => {
    test.use({ locale });

    test("the user types the word, the account is erased and sign-in says so once", async ({ page }) => {
      const me = persona();
      await signIn(page, me);
      await seed(page);
      expect((await owned(page)).plans).toBeGreaterThanOrEqual(1);

      await openDelete(page);
      await expect(page.locator("#account-delete-submit")).toBeDisabled();
      await expect(page.locator("#account-delete-confirmation-label")).toContainText(word);

      await deleteWith(page, word.toLowerCase());

      await expect(page).toHaveURL(/\/sign-in$/);
      await expect(page.locator("#notice-account-deleted")).toBeVisible();
      await expect(page.locator("#notice-account-deleted")).toContainText(title);
      await expect(page.locator("#notice-account-deleted")).toHaveAttribute("lang", locale);

      await page.reload();
      await expect(page.locator("#notice-account-deleted")).toHaveCount(0);

      // Nothing is reachable any more, and signing in again starts an empty account.
      await page.goto("/plan");
      await expect(page).toHaveURL(/\/sign-in/);

      const popup = await openConsent(page);
      await fillConsent(popup, me);
      await popup.locator("#sim-continue").click();
      await expect(page).toHaveURL(/\/plan$/);
      await expect(page.locator("#welcome-intro")).toBeVisible();
      expect(await owned(page)).toEqual({ status: 200, exercises: 0, plans: 0, tempo: 0 });
    });
  });
}

test("US1: the other language's word does not arm the button", async ({ page }) => {
  await signIn(page, persona());
  await page.goto("/account/delete");
  await expect(page.locator(".phx-connected")).toBeVisible();

  await page.locator("#account-delete-confirmation").fill("DELETE");
  await expect(page.locator("#account-delete-submit")).toBeDisabled();
  await expect(page.locator("#account-delete-submit")).not.toHaveAttribute("data-armed", "true");

  await page.locator("#account-delete-confirmation").fill("EXCLUIR");
  await expect(page.locator("#account-delete-submit")).toBeEnabled();
  await expect(page.locator("#account-delete-submit")).toHaveAttribute("data-armed", "true");
});

test.describe("US2 in English", () => {
  test.use({ locale: "en-US" });

  // US2: changing my mind leaves everything as it was.

  async function expectIntact(page: Page, before: Awaited<ReturnType<typeof owned>>) {
    expect(await owned(page)).toEqual(before);
  }

  test("US2: Cancel after typing the word leaves the account and data intact", async ({ page }) => {
    await signIn(page, persona());
    await seed(page);
    const before = await owned(page);

    await openDelete(page);
    await page.locator("#account-delete-confirmation").fill("DELETE");
    await expect(page.locator("#account-delete-submit")).toBeEnabled();
    await page.locator("#account-delete-cancel").click();

    await expect(page).toHaveURL(/\/plan$/);
    await expectIntact(page, before);
  });

  test("US2: the back link returns to the plan with nothing erased", async ({ page }) => {
    await signIn(page, persona());
    await seed(page);
    const before = await owned(page);

    await openDelete(page);
    await page.locator("#account-delete-confirmation").fill("DELETE");
    await page.locator("#account-delete-back").click();

    await expect(page).toHaveURL(/\/plan$/);
    await expectIntact(page, before);
  });

  test("US2: browser back and closing the tab erase nothing", async ({ page, context }) => {
    await signIn(page, persona());
    await seed(page);
    const before = await owned(page);

    await openDelete(page);
    await page.locator("#account-delete-confirmation").fill("DELETE");
    await page.goBack();
    await expect(page).not.toHaveURL(/\/account\/delete/);
    await expectIntact(page, before);

    const second = await context.newPage();
    await second.goto("/account/delete");
    await expect(second.locator(".phx-connected")).toBeVisible();
    await second.locator("#account-delete-confirmation").fill("DELETE");
    await second.close();

    await page.goto("/plan");
    await expectIntact(page, before);
  });

  test("US2: wrong, empty and other-language words never arm the button", async ({ page }) => {
    await signIn(page, persona());
    await page.goto("/account/delete");
    await expect(page.locator(".phx-connected")).toBeVisible();

    const submit = page.locator("#account-delete-submit");
    for (const word of ["", "   ", "nope", "DELET", "EXCLUIR"]) {
      await page.locator("#account-delete-confirmation").fill(word);
      await expect(submit).toBeDisabled();
      await expect(submit).not.toHaveAttribute("data-armed", "true");
    }

    // Arming and then breaking the word disarms again.
    await page.locator("#account-delete-confirmation").fill("DELETE");
    await expect(submit).toBeEnabled();
    await page.locator("#account-delete-confirmation").fill("DELETE!");
    await expect(submit).toBeDisabled();
  });

  test("US2: the keyboard path reaches every control in order with visible focus", async ({ page }) => {
    await signIn(page, persona());
    await page.goto("/account/delete");
    await expect(page.locator(".phx-connected")).toBeVisible();

    const focusOutline = async (id: string) => {
      const el = page.locator(`#${id}`);
      await expect(el).toBeFocused();
      const style = await el.evaluate(node => {
        const s = getComputedStyle(node);
        return { width: parseFloat(s.outlineWidth), style: s.outlineStyle, shadow: s.boxShadow };
      });
      expect(style.style !== "none" && style.width > 0 || style.shadow !== "none").toBe(true);
    };

    await page.locator("#account-delete-back").focus();
    await focusOutline("account-delete-back");
    await page.keyboard.press("Tab");
    await focusOutline("account-delete-export-link");
    await page.keyboard.press("Tab");
    await expect(page.locator("#account-delete-confirmation")).toBeFocused();
    await page.keyboard.type("DELETE");
    await page.keyboard.press("Tab");
    await focusOutline("account-delete-cancel");
    await page.keyboard.press("Tab");
    await focusOutline("account-delete-submit");
    await expect(page.locator("#account-delete-submit")).toBeEnabled();
  });
});

// US4: a failure leaves nothing half-done.

async function seam(page: Page, path: string) {
  const csrf = await page.locator("meta[name='csrf-token']").getAttribute("content");
  const response = await page.request.post(`/__test__/account/${path}`, { form: { _csrf_token: csrf ?? "" } });
  expect(response.status()).toBe(204);
}

test.describe("US4 in English", () => {
  test.use({ locale: "en-US" });

  test("US4: a failed deletion shows the error, keeps everything, and the retry succeeds", async ({ page }) => {
    await signIn(page, persona());
    await seed(page);
    const before = await owned(page);
    await openDelete(page);

    await seam(page, "fail-next-delete");
    await deleteWith(page, "DELETE");

    const error = page.locator("#account-delete-error");
    await expect(error).toBeVisible();
    await expect(error).toHaveAttribute("role", "alert");
    await expect(error).not.toContainText(/503|failed_|error code/i);
    await expect(page.locator("#account-delete-retry")).toBeFocused();
    await expect(page).toHaveURL(/\/account\/delete$/);

    // Still signed in with all the data present.
    expect(await owned(page)).toEqual(before);

    await page.locator("#account-delete-retry").click();
    await expect(page).toHaveURL(/\/sign-in$/);
    await expect(page.locator("#notice-account-deleted")).toBeVisible();
  });

  test("US4: a double submit and a second tab produce one deletion", async ({ page, context }) => {
    await signIn(page, persona());
    await seed(page);
    await openDelete(page);

    const second = await context.newPage();
    await second.goto("/account/delete");
    await expect(second.locator(".phx-connected")).toBeVisible();
    await second.locator("#account-delete-confirmation").fill("DELETE");
    await expect(second.locator("#account-delete-submit")).toBeEnabled();

    await page.locator("#account-delete-confirmation").fill("DELETE");
    await expect(page.locator("#account-delete-submit")).toBeEnabled();
    await seam(page, "delay-next-delete?ms=1500");

    // Two presses in the same tick, then the other tab while the first request is in flight.
    await page.evaluate(() => {
      const button = document.querySelector<HTMLButtonElement>("#account-delete-submit")!;
      button.click();
      button.click();
    });
    await expect(page.locator("#account-delete-busy")).toBeVisible();
    await second.locator("#account-delete-submit").click();

    await expect(page).toHaveURL(/\/sign-in$/);
    await expect(second).toHaveURL(/\/sign-in$/);
    await expect(second.locator("#account-delete-error")).toHaveCount(0);
    await expect
      .poll(async () => (await page.locator("#notice-account-deleted").count()) + (await second.locator("#notice-account-deleted").count()))
      .toBeGreaterThan(0);
    expect(
      (await page.locator("#notice-account-deleted").count()) + (await second.locator("#notice-account-deleted").count()),
    ).toBeLessThanOrEqual(1);
  });

  test("US4: offline disables the submit and going back online restores the state", async ({ page, context }) => {
    await signIn(page, persona());
    await openDelete(page);
    await page.locator("#account-delete-confirmation").fill("DELETE");
    await expect(page.locator("#account-delete-submit")).toBeEnabled();

    await context.setOffline(true);
    await expect(page.locator("#account-delete-offline")).toBeVisible();
    await expect(page.locator("#account-delete-submit")).toBeDisabled();

    await context.setOffline(false);
    await expect(page.locator("#account-delete-offline")).toBeHidden();
    await expect(page.locator("#account-delete-submit")).toBeEnabled();
  });

  test("US4: a second browser signed in as the same account is sent to sign-in", async ({ page, browser }) => {
    const me = persona();
    await signIn(page, me);
    await seed(page);

    const other = await browser.newContext({ locale: "en-US" });
    const otherPage = await other.newPage();
    await signIn(otherPage, me);

    await openDelete(page);
    await deleteWith(page, "DELETE");
    await expect(page).toHaveURL(/\/sign-in$/);

    await otherPage.goto("/plan");
    await expect(otherPage).toHaveURL(/\/sign-in/);
    await other.close();
  });

  test("US4: the device queue of the deleted owner is discarded while recordings remain", async ({ page }) => {
    await signIn(page, persona());
    await seed(page);

    await page.evaluate(async () => {
      const owner = document.body.dataset.userId!;
      const open = (name: string, setup: (db: IDBDatabase) => void) =>
        new Promise<IDBDatabase>((resolve, reject) => {
          // No version: the app may already have opened its own database at a newer one.
          const req = indexedDB.open(name);
          req.onupgradeneeded = () => setup(req.result);
          req.onsuccess = () => resolve(req.result);
          req.onerror = () => reject(req.error);
        });
      const db = await open("guitar-ritual", d => {
        if (!d.objectStoreNames.contains("day_states")) d.createObjectStore("day_states");
        if (!d.objectStoreNames.contains("outbox")) d.createObjectStore("outbox", { keyPath: "seq", autoIncrement: true });
      });
      await new Promise<void>((resolve, reject) => {
        const tx = db.transaction("outbox", "readwrite");
        tx.objectStore("outbox").put({ owner_id: owner, kind: "tempo_logged", payload: {} });
        tx.oncomplete = () => resolve();
        tx.onerror = () => reject(tx.error);
      });
      db.close();
      const rec = await open("fretmonk-test-recordings", d => d.createObjectStore("clips", { keyPath: "id" }));
      await new Promise<void>((resolve, reject) => {
        const tx = rec.transaction("clips", "readwrite");
        tx.objectStore("clips").put({ id: "take-1" });
        tx.oncomplete = () => resolve();
        tx.onerror = () => reject(tx.error);
      });
      rec.close();
    });

    await openDelete(page);
    await deleteWith(page, "DELETE");
    await expect(page).toHaveURL(/\/sign-in$/);

    const left = await page.evaluate(async () => {
      const count = (name: string, store: string) =>
        new Promise<number>((resolve, reject) => {
          const req = indexedDB.open(name);
          req.onsuccess = () => {
            const db = req.result;
            const get = db.transaction(store).objectStore(store).count();
            get.onsuccess = () => {
              db.close();
              resolve(get.result);
            };
            get.onerror = () => reject(get.error);
          };
          req.onerror = () => reject(req.error);
        });
      return { queue: await count("guitar-ritual", "outbox"), recordings: await count("fretmonk-test-recordings", "clips") };
    });
    expect(left).toEqual({ queue: 0, recordings: 1 });
  });
});

// contracts/ui-delete-screen.md § 6: the screen holds at both widths.
for (const width of [1440, 320]) {
  test(`layout at ${width}: no horizontal overflow and 44-point targets`, async ({ page }) => {
    await page.setViewportSize({ width, height: 900 });
    await signIn(page, persona());
    await page.goto("/account/delete");
    await expect(page.locator("#account-delete-title")).toBeVisible();
    await expectNoPageHScroll(page);
    await expectTargetsLargeEnough(page);
  });
}
