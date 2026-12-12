import { test, expect, type Page } from "@playwright/test";
import AxeBuilder from "@axe-core/playwright";
import { signInFresh } from "../support/exercises";
import { seedPlan } from "../support/plans";
import { expectTargetsLargeEnough } from "../support/targets";

// 037 accessibility of the publish flow: every field has a label, hints and errors are tied to
// their field with aria-describedby, refusals are announced with role="alert" and changes with
// role="status".
test.use({ locale: "en-US" });

async function expectNoViolations(page: Page) {
  const results = await new AxeBuilder({ page }).withTags(["wcag2a", "wcag2aa", "wcag21a", "wcag21aa"]).analyze();
  expect(results.violations).toEqual([]);
}

for (const width of [320, 1920]) {
  test(`the form and the preview pass axe and target size at ${width} px`, async ({ page }) => {
    await page.setViewportSize({ width, height: 900 });
    await signInFresh(page);
    const planId = await seedPlan(page, [{ day: 1, count: 2, duration_minutes: 15 }]);

    await page.goto(`/plan/${planId}/publish`);
    await expect(page.locator(".phx-connected").first()).toBeVisible();
    await expectNoViolations(page);
    await expectTargetsLargeEnough(page);

    await page.locator("#publish-title").fill("Accessible plan");
    await page.locator("#publish-description").fill("About it");
    await page.locator("label.chip:has(#publish-level-beginner)").click();
    await page.locator("label.chip:has(#publish-topic-technique)").click();
    await page.locator("#publish-continue").click();
    await expect(page.locator("#publish-preview")).toBeVisible();
    await expectNoViolations(page);
    await expectTargetsLargeEnough(page);
  });
}

test("fields are labelled and an invalid form names its errors", async ({ page }) => {
  await signInFresh(page);
  const planId = await seedPlan(page, [{ day: 1, count: 1, duration_minutes: 15 }]);
  await page.goto(`/plan/${planId}/publish`);
  await expect(page.locator(".phx-connected").first()).toBeVisible();

  await expect(page.locator("label[for='publish-title']")).toBeVisible();
  await expect(page.locator("label[for='publish-description']")).toBeVisible();
  await expect(page.locator("fieldset#publish-level > legend")).toBeVisible();
  await expect(page.locator("fieldset#publish-topics > legend")).toBeVisible();

  await page.locator("#publish-continue").click();
  await expect(page.locator("#publish-form")).toBeVisible();
  // The title is prefilled with the plan name, so the empty required description carries the error.
  const described = await page.locator("#publish-description").getAttribute("aria-describedby");
  expect(described).toBeTruthy();
  for (const id of described!.split(" ")) {
    await expect(page.locator(`#${id}`)).toBeVisible();
  }
  await expect(page.locator("#publish-description")).toHaveAttribute("aria-invalid", "true");
  const groupDescribed = await page.locator("#publish-topics").getAttribute("aria-describedby");
  expect(groupDescribed).toBeTruthy();
  await expect(page.locator(`#${groupDescribed}`)).toBeVisible();
});
