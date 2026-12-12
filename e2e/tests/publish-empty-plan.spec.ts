import { test, expect } from "@playwright/test";
import { signIn } from "../support/auth";
import { seedPlan } from "../support/plans";

// 037 US4 (FR-004): a plan without blocks cannot be published, and the screen says why.
test.use({ locale: "en-US" });

test("an empty plan shows a disabled publish action with its explanation", async ({ page }) => {
  const id = `${Date.now()}-${Math.random().toString(36).slice(2, 8)}`;
  await signIn(page, { sub: `empty-${id}`, email: `empty-${id}@example.com`, name: "Empty Tester" });
  const planId = await seedPlan(page, []);

  await page.goto(`/plan/${planId}`);
  await expect(page.locator(".phx-connected").first()).toBeVisible();
  const publish = page.locator("#plan-publish");
  await expect(publish).toBeDisabled();
  await expect(publish).toHaveAttribute("aria-describedby", "plan-publish-hint");
  await expect(page.locator("#plan-publish-hint")).toContainText("Add at least one block");

  // Going to the publish address directly is refused and sends the owner back to the plan.
  await page.goto(`/plan/${planId}/publish`);
  await expect(page).toHaveURL(new RegExp(`/plan/${planId}$`));
  await expect(page.locator("#publish-form")).toHaveCount(0);
});
