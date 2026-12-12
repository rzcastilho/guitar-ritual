import { test, expect } from "@playwright/test";
import { signIn } from "../support/auth";
import { deleteAllPlans, loadStarterPlans, openGallery, publishPlan } from "../support/gallery";
import { seedPlan } from "../support/plans";

// 038 US3: withdrawing removes the publication from the gallery at once, a copy of it is refused,
// and publishing again later reuses the same address. Gallery data is global, so run serially.
test.describe.configure({ mode: "serial" });
test.use({ locale: "en-US" });

function persona(label: string, name: string) {
  const id = `${Date.now()}-${Math.random().toString(36).slice(2, 8)}`;
  return { sub: `withdraw-${label}-${id}`, email: `withdraw-${label}-${id}@example.com`, name };
}

test.beforeEach(async ({ request }) => {
  await deleteAllPlans(request);
  await loadStarterPlans(request);
});

test("cancel changes nothing; confirm withdraws; a copy is refused; republishing keeps the address", async ({ browser, page }) => {
  const title = `Withdraw ${Date.now()}`;
  const readerContext = await browser.newContext({ locale: "en-US" });
  const reader = await readerContext.newPage();

  await signIn(page, persona("a", "Ana Souza"));
  const planId = await seedPlan(page, [{ day: 1, count: 2, duration_minutes: 20 }], { name: `Plan ${title}` });
  await publishPlan(page, planId, { title });
  const href = (await page.locator("#plan-published-link").getAttribute("href")) ?? "";

  await signIn(reader, persona("b", "Bruno Lima"));
  await reader.goto(href);
  await expect(reader.locator("#gallery-plan-title")).toHaveText(title);

  // Cancel: nothing changes.
  await page.locator("#plan-withdraw").click();
  await expect(page.locator("#plan-withdraw-panel")).toBeFocused();
  await expect(page.locator("#plan-withdraw-heading")).toContainText(`Plan ${title}`);
  await expect(page.locator("#plan-withdraw-body")).toBeVisible();
  await page.locator("#plan-withdraw-cancel").click();
  await expect(page.locator("#plan-withdraw-panel")).toHaveCount(0);
  await expect(page.locator("#plan-withdraw")).toBeFocused();
  await expect(page.locator("#plan-published")).toBeVisible();

  // Confirm.
  await page.locator("#plan-withdraw").click();
  await page.locator("#plan-withdraw-confirm").click();
  await expect(page.locator("#plan-action-status")).toHaveAttribute("role", "status");
  await expect(page.locator("#plan-published")).toHaveCount(0);
  await expect(page.locator("#plan-update-publication")).toHaveCount(0);
  await expect(page.locator("#plan-publish")).toBeVisible();

  // The reader, still on the detail, is refused the copy; nothing is created.
  await reader.locator("#gallery-copy").click();
  await expect(reader.locator("#gallery-copy-question")).toHaveCount(0);
  await reader.goto("/plans");
  await expect(reader.locator("#plans-list > li")).toHaveCount(0);
  await openGallery(reader, `?source=community&q=${encodeURIComponent(title)}`);
  await expect(reader.locator("#gallery_plans > li")).toHaveCount(0);

  // Republish: prefilled, same address, listed again.
  await page.locator("#plan-publish").click();
  await expect(page).toHaveURL(new RegExp(`/plan/${planId}/publish$`));
  await expect(page.locator(".phx-connected").first()).toBeVisible();
  await expect(page.locator("#publish-title")).toHaveValue(title);
  await page.locator("#publish-continue").click();
  await page.locator("#publish-confirm").click();
  await expect(page.locator("#plan-published")).toBeVisible();
  expect(await page.locator("#plan-published-link").getAttribute("href")).toBe(href);

  await reader.goto(href);
  await expect(reader.locator("#gallery-plan-title")).toHaveText(title);

  await readerContext.close();
});
