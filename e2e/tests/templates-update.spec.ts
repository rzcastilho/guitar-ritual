import { test, expect } from "@playwright/test";
import { TUESDAY_NOON } from "../support/practice";
import { addFromLibrary, createPlanBoard } from "../support/plans";
import { saveExercise, signInFresh } from "../support/exercises";
import { mintTeamToken, openLibrary, pushTemplates, template } from "../support/templates";

// US5 (SC-006): a team update reaches the template and plan blocks, never a customized copy or
// the block's own duration.

test.use({ timezoneId: "America/Sao_Paulo" });

test("updating a template changes it and its blocks but not the copy or the block duration", async ({
  page,
  request,
}) => {
  const id = `${Date.now()}-${Math.random().toString(36).slice(2, 8)}`;
  const name = `Arpejo ${id}`;
  const key = `upd-${id}`;
  const token = await mintTeamToken(request);
  await pushTemplates(request, token, [template(key, name, { default_duration_minutes: 20 })]);

  await page.clock.install({ time: TUESDAY_NOON });
  await signInFresh(page);

  // Customize and save the user's own copy.
  await openLibrary(page);
  await page.locator("#exercises-count").waitFor();
  await page.locator("#exercise-search").fill(id);
  await page.locator("#exercises li", { hasText: id }).locator("a").first().click();
  await page.locator("#template-customize").click();
  await expect(page.locator(".phx-connected")).toBeVisible();
  await saveExercise(page);
  await expect(page).toHaveURL(/\/exercises\/[0-9a-f-]{36}/);

  // Plan the template today.
  await createPlanBoard(page);
  await page.locator("#day-2-select").click();
  await addFromLibrary(page, name);
  const block = page.locator("#day-2 .plan-block", { hasText: name });
  await expect(block).toHaveCount(1);
  const before = await block.textContent();

  // Team update.
  const renamed = `Arpejo novo ${id}`;
  const updated = await pushTemplates(request, token, [
    template(key, renamed, { default_duration_minutes: 45 }),
  ]);
  expect(JSON.stringify(updated)).toContain("updated");

  await page.reload();
  await page.locator("#day-2-select").click();
  const newBlock = page.locator("#day-2 .plan-block", { hasText: renamed });
  await expect(newBlock).toHaveCount(1);
  await expect(newBlock).toContainText("20");
  await expect(newBlock).not.toContainText("45");
  expect(before).toContain("20");

  // The copy keeps the old text; the template shows the new one.
  await openLibrary(page);
  await page.locator("#exercises-count").waitFor();
  await page.locator("#exercise-search").fill(id);
  const rows = page.locator("#exercises li");
  await expect(rows.filter({ hasText: renamed })).toHaveCount(1);
  await expect(rows.filter({ hasText: name }).locator("[data-role=origin-badge][data-origin=own]")).toHaveCount(1);
});
