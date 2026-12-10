import { test, expect } from "@playwright/test";
import { TUESDAY_NOON, openPractice } from "../support/practice";
import { addFromLibrary, createPlanBoard } from "../support/plans";
import { signInFresh } from "../support/exercises";
import { loadTemplates, template } from "../support/templates";

// US2: a template can be planned, practiced, and a clean tempo logged under its name.

test.use({ timezoneId: "America/Sao_Paulo" });

test("a template is added to a block, practiced, and its clean tempo is listed under its name", async ({
  page,
  request,
}) => {
  const id = `${Date.now()}-${Math.random().toString(36).slice(2, 8)}`;
  const name = `Cromático ${id}`;
  await loadTemplates(request, [template(`plan-${id}`, name, { default_start_bpm: 80, default_target_bpm: 120 })]);

  await page.clock.install({ time: TUESDAY_NOON });
  await signInFresh(page);
  await createPlanBoard(page);

  await expect(page.locator("#library-items li", { hasText: id }).locator("button[data-origin=template]")).toBeVisible();
  await page.locator("#day-2-select").click();
  await addFromLibrary(page, name);

  const block = page.locator("#day-2 .plan-block", { hasText: name });
  await expect(block).toHaveCount(1);
  // The block button carries the origin; the rebuilt block shows no badge (015 ui-plan-screen § 2.1).
  await expect(block.locator("button.plan-block-select[data-origin=template]")).toBeVisible();

  await block.locator("button").first().click();
  await page.locator("#block-metronome").click();

  await openPractice(page);
  await expect(page.locator("#practice-engine")).toContainText(name);
  await page.locator("#tempo-log-add").click();
  await page.clock.runFor(1100);
  await expect(page.locator("#tempo-log-list > li")).toHaveCount(1);
  await expect(page.locator("#tempo-log-list > li").first()).toContainText("80");
});
