import { test, expect } from "@playwright/test";
import { signIn } from "../support/auth";
import {
  deleteAllPlans,
  editPlanBlock,
  loadStarterPlans,
  openGallery,
  publishPlan,
  teamWithdraw,
} from "../support/gallery";
import { openPlans, seedPlan } from "../support/plans";
import { mintTeamToken } from "../support/templates";

// 040 US2: the author sees the team withdrawal, cannot publish until the plan's content differs
// from the withdrawn snapshot, and then republishes the same publication. Gallery data is global,
// so run serially.
test.describe.configure({ mode: "serial" });
test.use({ locale: "en-US" });

function persona(label: string, name: string) {
  const id = `${Date.now()}-${Math.random().toString(36).slice(2, 8)}`;
  return { sub: `moderation-${label}-${id}`, email: `moderation-${label}-${id}@example.com`, name };
}

test.beforeEach(async ({ request }) => {
  await deleteAllPlans(request);
  await loadStarterPlans(request);
});

test("the author sees the withdrawal, must change the plan and republishes the same publication", async ({ browser, page, request }) => {
  const title = `Withdrawn ${Date.now()}`;
  const otherContext = await browser.newContext({ locale: "en-US" });
  const other = await otherContext.newPage();
  const token = await mintTeamToken(request, "Ana (author flow)");

  await signIn(page, persona("author", "Ana Souza"));
  const planId = await seedPlan(page, [{ day: 1, count: 2, duration_minutes: 20 }], { name: `Plan ${title}` });
  await publishPlan(page, planId, { title });
  const href = (await page.locator("#plan-published-link").getAttribute("href")) ?? "";
  const publicationId = href.split("/gallery/publications/")[1];

  await teamWithdraw(request, token, publicationId, "reason the author must not see");

  // The notice and the My plans tag appear; no publish or published-state action is offered.
  await page.goto(`/plan/${planId}`);
  await expect(page.locator(".phx-connected").first()).toBeVisible();
  await expect(page.locator("#plan-team-withdrawn")).toBeVisible();
  await expect(page.locator("#plan-team-withdrawn")).not.toContainText("reason the author must not see");
  for (const id of ["plan-publish", "plan-published", "plan-unpublished-changes", "plan-update-publication", "plan-withdraw"]) {
    await expect(page.locator(`#${id}`)).toHaveCount(0);
  }
  await openPlans(page);
  await expect(page.locator(`#plans-team-withdrawn-${planId}`)).toBeVisible();
  await expect(page.locator(`#plans-published-${planId}`)).toHaveCount(0);

  // A direct visit to the publish page is sent back to the plan.
  await page.goto(`/plan/${planId}/publish`);
  await expect(page).toHaveURL(new RegExp(`/plan/${planId}$`));
  await expect(page.locator("#plan-publish")).toHaveCount(0);

  // A plan-name edit does not lift the block.
  await openPlans(page);
  await page.goto(`/plan/${planId}`);
  await expect(page.locator("#plan-team-withdrawn")).toBeVisible();
  await expect(page.locator("#plan-publish")).toHaveCount(0);

  // A block change offers publishing with the form prefilled.
  await editPlanBlock(page, planId, 1);
  await page.goto(`/plan/${planId}`);
  await expect(page.locator("#plan-publish")).toBeVisible();
  await page.locator("#plan-publish").click();
  await expect(page.locator("#publish-form")).toBeVisible();
  await expect(page.locator("#publish-title")).toHaveValue(title);
  await page.goBack();

  // Reverting the change blocks it again.
  const revert = await page.context().newPage();
  await revert.goto(`/plan/${planId}`);
  await expect(revert.locator(".phx-connected").first()).toBeVisible();
  await revert.locator("#day-1 .plan-block-select").first().click();
  await revert.locator("#block-duration-stepper-decrease").click();
  await expect(revert.locator("#block-duration")).toHaveValue("20");
  await revert.close();
  await page.goto(`/plan/${planId}`);
  await expect(page.locator("#plan-team-withdrawn")).toBeVisible();
  await expect(page.locator("#plan-publish")).toHaveCount(0);

  // Change again and publish: the same publication returns with new content and the notice goes.
  await editPlanBlock(page, planId, 1);
  await page.goto(`/plan/${planId}/publish`);
  await expect(page.locator("#publish-form")).toBeVisible();
  await expect(page.locator(".phx-connected").first()).toBeVisible();
  await page.locator("#publish-continue").click();
  await expect(page.locator("#publish-preview")).toBeVisible();
  await page.locator("#publish-confirm").click();
  await expect(page).toHaveURL(new RegExp(`/plan/${planId}$`));
  await expect(page.locator("#plan-published")).toBeVisible();
  await expect(page.locator("#plan-team-withdrawn")).toHaveCount(0);
  await expect(page.locator("#plan-published-link")).toHaveAttribute("href", `/gallery/publications/${publicationId}`);

  // Another user sees no trace of the withdrawal, only the republished publication.
  await signIn(other, persona("other", "Bruno Lima"));
  await openGallery(other, `?source=community&q=${encodeURIComponent(title)}`);
  await expect(other.locator("#gallery_plans > li")).toHaveCount(1);
  await other.goto("/plan");
  await expect(other.locator("#plan-team-withdrawn")).toHaveCount(0);

  await otherContext.close();
});
