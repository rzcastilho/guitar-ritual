import { test, expect } from "@playwright/test";
import { deletePlanTwice, openPlans, seedPlan, signInFresh } from "../support/plans";

// US4 #1, #2, #4–#6: two-press delete; nothing is activated for the user. 053 US5: the delete note
// says whether other plans stay active.

test.beforeEach(async ({ page }) => {
  await signInFresh(page);
});

test("#1 the first press only arms the button and names the plan; Escape changes nothing", async ({ page }) => {
  const technique = await seedPlan(page, [], { name: "Technique" });
  await seedPlan(page, [], { name: "Repertoire", active: false });

  await openPlans(page);
  const del = page.locator(`#plans-delete-${technique}`);
  await del.click();
  await expect(del).toHaveAttribute("data-state", "armed");
  await expect(del).toContainText("Confirmar exclusão");
  await expect(page.locator(`#plans-delete-hint-${technique}`)).toContainText("Technique");

  await page.keyboard.press("Escape");
  await expect(del).toHaveAttribute("data-state", "idle");
  await expect(page.locator("#plans-list > li")).toHaveCount(2);
});

test("#2 deleting the only active plan activates none, notes it and shows the notice", async ({ page }) => {
  const technique = await seedPlan(page, [{ day: 1, count: 1, duration_minutes: 10 }], { name: "Technique" });
  await seedPlan(page, [], { name: "Repertoire", active: false });

  await openPlans(page);
  await expect(page.locator(`#plans-delete-${technique}`)).toHaveAttribute("data-hint", /Este é o seu único plano ativo\. Nenhum outro plano será ativado\./);
  await deletePlanTwice(page, page.locator(`#plans-delete-${technique}`));

  await expect(page.locator("#plans-list > li")).toHaveCount(1);
  await expect(page.locator("#plans-list")).not.toContainText("Technique");
  await expect(page.locator("#plans-no-active-notice")).toBeVisible();
  await expect(page.locator("[id^='plans-active-tag-']")).toHaveCount(0);
  await expect(page.locator("#plans-action-status")).toBeVisible();
});

test("#3 Practice leads to the choice when no plan is active", async ({ page }) => {
  const technique = await seedPlan(page, [], { name: "Technique" });
  await seedPlan(page, [], { name: "Repertoire", active: false });

  await openPlans(page);
  await deletePlanTwice(page, page.locator(`#plans-delete-${technique}`));
  await expect(page.locator("#plans-no-active-notice")).toBeVisible();

  await page.goto("/practice");
  await expect(page.locator("#practice-no-active-plan")).toBeVisible();
  await page.locator("#practice-choose-plan").click();
  await expect(page).toHaveURL(/\/plans$/);
  await expect(page.locator("#plans-list")).toBeVisible();
});

test("#4 deleting a plan that is not active leaves the active one alone", async ({ page }) => {
  const technique = await seedPlan(page, [], { name: "Technique" });
  const repertoire = await seedPlan(page, [], { name: "Repertoire", active: false });

  await openPlans(page);
  await deletePlanTwice(page, page.locator(`#plans-delete-${repertoire}`));

  await expect(page.locator("#plans-list > li")).toHaveCount(1);
  await expect(page.locator(`#plans-active-tag-${technique}`)).toBeVisible();
  await expect(page.locator("#plans-no-active-notice")).toHaveCount(0);
});

test("#5 deleting the last plan returns to the empty state", async ({ page }) => {
  const technique = await seedPlan(page, [], { name: "Technique" });

  await openPlans(page);
  await deletePlanTwice(page, page.locator(`#plans-delete-${technique}`));

  await expect(page.locator("#plans-empty")).toBeVisible();
  await expect(page.locator("#plans-empty-scratch")).toBeVisible();
});

test("#6 a plan deleted in another tab leaves the row gone and nothing breaks", async ({ page, context }) => {
  await seedPlan(page, [], { name: "Technique" });
  const repertoire = await seedPlan(page, [], { name: "Repertoire", active: false });

  await openPlans(page);
  const other = await context.newPage();
  await openPlans(other);
  await deletePlanTwice(other, other.locator(`#plans-delete-${repertoire}`));
  await expect(other.locator("#plans-list > li")).toHaveCount(1);

  await deletePlanTwice(page, page.locator(`#plans-delete-${repertoire}`));
  await expect(page.locator("#plans-list > li")).toHaveCount(1);
  await expect(page.locator("#plans-list")).not.toContainText("Repertoire");
});

test("#7 deleting one of two active plans keeps the other active, says so, and shows no notice", async ({ page }) => {
  const technique = await seedPlan(page, [], { name: "Technique" });
  const repertoire = await seedPlan(page, [], { name: "Repertoire", active: true });
  const idle = await seedPlan(page, [], { name: "Idle", active: false });

  await openPlans(page);
  await expect(page.locator(`#plans-delete-${technique}`)).toHaveAttribute("data-hint", /Este plano está ativo\. Seus outros planos ativos continuam ativos\./);
  await expect(page.locator(`#plans-delete-${idle}`)).not.toHaveAttribute("data-hint", /ativo/);

  await deletePlanTwice(page, page.locator(`#plans-delete-${technique}`));
  await expect(page.locator("#plans-list > li")).toHaveCount(2);
  await expect(page.locator(`#plans-active-tag-${repertoire}`)).toBeVisible();
  await expect(page.locator("#plans-no-active-notice")).toHaveCount(0);
  // With a single active plan left, the note changes to the only-active one.
  await expect(page.locator(`#plans-delete-${repertoire}`)).toHaveAttribute("data-hint", /único plano ativo/);
});
