import { test, expect } from "@playwright/test";
import { signIn } from "../support/auth";
import { deleteAllPlans, loadStarterPlans, openGallery, publishPlan } from "../support/gallery";
import { deletePlanTwice, openPlans, seedPlan } from "../support/plans";

// 038 US4: deleting a published plan withdraws its publication; copies other people made stay.
// Gallery data is global, so run serially.
test.describe.configure({ mode: "serial" });
test.use({ locale: "en-US" });

function persona(label: string, name: string) {
  const id = `${Date.now()}-${Math.random().toString(36).slice(2, 8)}`;
  return { sub: `delete-${label}-${id}`, email: `delete-${label}-${id}@example.com`, name };
}

test.beforeEach(async ({ request }) => {
  await deleteAllPlans(request);
  await loadStarterPlans(request);
});

test("the armed hint of a published plan names the withdrawal; deleting removes it from the gallery and keeps a reader's copy", async ({ browser, page }) => {
  const title = `Delete ${Date.now()}`;
  const readerContext = await browser.newContext({ locale: "en-US" });
  const reader = await readerContext.newPage();

  await signIn(page, persona("a", "Ana Souza"));
  const publishedId = await seedPlan(page, [{ day: 1, count: 1, duration_minutes: 20 }], { name: "Published one" });
  const plainId = await seedPlan(page, [{ day: 1, count: 1, duration_minutes: 20 }], { name: "Plain one", active: false });
  await publishPlan(page, publishedId, { title });

  await signIn(reader, persona("b", "Bruno Lima"));
  await openGallery(reader, `?source=community&q=${encodeURIComponent(title)}`);
  await reader.locator("#gallery_plans > li a").click();
  await reader.locator("#gallery-copy").click();
  await reader.locator("#gallery-copy-not-now").click();
  await expect(reader.locator("#plan-origin")).toContainText(title);

  await openPlans(page);
  await expect(page.locator(`#plans-published-${publishedId}`)).toBeVisible();
  await expect(page.locator(`#plans-published-${plainId}`)).toHaveCount(0);

  const plain = page.locator(`#plans-delete-${plainId}`);
  await plain.click();
  await expect(page.locator(`#plans-delete-hint-${plainId}`)).not.toContainText("publication");
  await page.keyboard.press("Escape");

  const published = page.locator(`#plans-delete-${publishedId}`);
  await published.click();
  await expect(published).toHaveAttribute("data-state", "armed");
  await expect(page.locator(`#plans-delete-hint-${publishedId}`)).toContainText("publication will be withdrawn");
  await published.click();
  await expect(page.locator(`#plans-published-${publishedId}`)).toHaveCount(0);
  await expect(page.locator("#plans-list > li")).toHaveCount(1);

  await openGallery(page, `?source=community&q=${encodeURIComponent(title)}`);
  await expect(page.locator("#gallery_plans > li")).toHaveCount(0);

  await reader.goto("/plans");
  await expect(reader.locator("#plans-list > li")).toHaveCount(1);
  await reader.locator("#plans-list a").first().click();
  await expect(reader.locator("#plan-origin")).toContainText(title);

  await readerContext.close();
});

test("deleting an unpublished plan keeps the usual flow", async ({ page }) => {
  await signIn(page, persona("c", "Ana Souza"));
  const id = await seedPlan(page, [], { name: "Plain" });
  await openPlans(page);
  await deletePlanTwice(page, page.locator(`#plans-delete-${id}`));
  await expect(page.locator("#plans-list > li")).toHaveCount(0);
});
