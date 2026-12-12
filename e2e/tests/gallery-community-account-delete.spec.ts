import { test, expect } from "@playwright/test";
import { signIn } from "../support/auth";
import { deleteAllPlans, loadStarterPlans, openGallery, publishPlan } from "../support/gallery";
import { seedPlan } from "../support/plans";

// 037 US4 (FR-016, SC-005): deleting an account erases its publications; copies made by others
// stay complete. Gallery data is global, so run serially.
test.describe.configure({ mode: "serial" });
test.use({ locale: "en-US" });

test.beforeEach(async ({ request }) => {
  await deleteAllPlans(request);
  await loadStarterPlans(request);
});

test("the publication disappears with its author's account but a copy remains", async ({ browser }) => {
  const id = `${Date.now()}-${Math.random().toString(36).slice(2, 8)}`;
  const title = `Gone${id}`;
  const author = await (await browser.newContext({ locale: "en-US" })).newPage();
  const reader = await (await browser.newContext({ locale: "en-US" })).newPage();

  await signIn(author, { sub: `pub-del-a-${id}`, email: `pub-del-a-${id}@example.com`, name: "Author" });
  await signIn(reader, { sub: `pub-del-b-${id}`, email: `pub-del-b-${id}@example.com`, name: "Reader" });
  const planId = await seedPlan(author, [{ day: 1, count: 2, duration_minutes: 20 }]);
  await publishPlan(author, planId, { title });

  // The reader finds and copies it.
  await openGallery(reader, `?source=community&q=${encodeURIComponent(title)}`);
  const card = reader.locator("#gallery_plans > li");
  await expect(card).toHaveCount(1);
  await card.locator("a").click();
  const detailUrl = reader.url();
  await reader.locator("#gallery-copy").click();
  await reader.locator("#gallery-copy-not-now").click();
  await expect(reader).toHaveURL(/\/plan\/[0-9a-f-]+$/);
  const copyUrl = reader.url();

  // The author deletes the account.
  await author.locator("#account-menu-trigger").click();
  await author.locator("#account-delete-link").click();
  await expect(author.locator(".phx-connected").first()).toBeVisible();
  await author.locator("#account-delete-confirmation").fill("DELETE");
  await author.locator("#account-delete-submit").click();
  await expect(author).toHaveURL(/\/sign-in$/);

  // Gone from list, search and detail.
  await openGallery(reader, `?source=community&q=${encodeURIComponent(title)}`);
  await expect(reader.locator("#gallery_plans > li")).toHaveCount(0);
  await reader.goto(detailUrl);
  await expect(reader.locator("#gallery-plan-title")).toHaveCount(0);

  // The copy is intact.
  await reader.goto(copyUrl);
  await expect(reader).toHaveURL(copyUrl);
  await expect(reader.locator("#plan-origin")).toContainText(title);
});
