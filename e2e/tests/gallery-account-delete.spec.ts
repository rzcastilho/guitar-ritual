import { test, expect, type Page } from "@playwright/test";
import { signIn } from "../support/auth";
import { deleteAllPlans, loadStarterPlans } from "../support/gallery";

// 036 delete my account, US3 (FR-010, FR-011). It loads the global Team gallery, so it lives in a
// gallery-* file: the Playwright config chains those after the specs that expect an empty library.

type Persona = { sub: string; email: string; name: string };

function persona(): Persona {
  const id = `${Date.now()}-${Math.random().toString(36).slice(2, 8)}`;
  return { sub: `delete-gallery-${id}`, email: `delete-gallery-${id}@example.com`, name: "Delete Tester" };
}

/** What the signed-in account owns, read from its own export. */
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

// US3: deleting one account leaves other users' copies and the Team gallery untouched.
test.describe("US3 in English", () => {
  test.use({ locale: "en-US" });
  test.describe.configure({ mode: "serial" });

  test.beforeEach(async ({ request }) => {
    await deleteAllPlans(request);
    await loadStarterPlans(request);
  });

  async function copyPlan(page: Page) {
    await page.goto("/gallery/plans/pentatonic-starter");
    await page.locator("#gallery-copy").click();
    await page.locator("#gallery-copy-not-now").click();
    await expect(page).toHaveURL(/\/plan\/[0-9a-f-]+$/);
    return page.url();
  }

  async function galleryTitles(page: Page) {
    await page.goto("/gallery");
    await expect(page.locator(".phx-connected")).toBeVisible();
    return page.locator("a[href^='/gallery/plans/']").evaluateAll(links => links.map(l => l.getAttribute("href")));
  }

  test("US3: the other user's copy of a Team plan stays complete and the gallery is unchanged", async ({ browser }) => {
    const contextA = await browser.newContext({ locale: "en-US" });
    const contextB = await browser.newContext({ locale: "en-US" });
    const pageA = await contextA.newPage();
    const pageB = await contextB.newPage();

    await signIn(pageA, persona());
    await signIn(pageB, persona());
    await copyPlan(pageA);
    const copyUrlB = await copyPlan(pageB);

    const ownedB = await owned(pageB);
    expect(ownedB.plans).toBeGreaterThanOrEqual(1);
    const galleryBefore = await galleryTitles(pageB);
    expect(galleryBefore.length).toBeGreaterThan(0);

    await openDelete(pageA);
    await deleteWith(pageA, "DELETE");
    await expect(pageA).toHaveURL(/\/sign-in$/);

    // B's copy, its blocks and its exercises are still there and open.
    expect(await owned(pageB)).toEqual(ownedB);
    await pageB.goto(copyUrlB);
    await expect(pageB).toHaveURL(copyUrlB);
    await expect(pageB.locator(".phx-connected")).toBeVisible();
    await expect(pageB.locator("#sign-in-notice")).toHaveCount(0);

    // The Team gallery lists the same plans.
    expect(await galleryTitles(pageB)).toEqual(galleryBefore);

    await contextA.close();
    await contextB.close();
  });
});
