import { test, expect } from "@playwright/test";
import { signInFresh } from "../support/exercises";
import { deleteAllPlans, loadStarterPlans } from "../support/gallery";

// US1: browse the team's plans (quickstart § gallery).
// The gallery is global data, so these specs run one at a time and own the plan table.
test.describe.configure({ mode: "serial" });

test.beforeEach(async ({ request }) => {
  await deleteAllPlans(request);
});

test("starter plans show as cards, newest first, with their fields", async ({ page, request }) => {
  await loadStarterPlans(request);
  await signInFresh(page);

  await page.locator("nav a[href='/gallery']").click();
  await expect(page).toHaveURL(/\/gallery$/);
  await expect(page.locator("nav a[href='/gallery']")).toHaveAttribute("aria-current", "page");
  await expect(page.locator("#gallery-heading")).toBeVisible();
  await expect(page.locator("#gallery-team")).toBeVisible();

  const cards = page.locator("#gallery_plans > li");
  await expect(cards).toHaveCount(6);
  await expect(page.locator("#gallery-count")).toContainText("6 planos");
  await expect(page.locator("#gallery-show-more")).toHaveCount(0);

  // Plans load in file order, so the last one in the file is the newest.
  const titles = await page.locator("#gallery_plans [data-role=title]").allTextContents();
  expect(titles[0].trim()).toBe("Improviso por todo o braço");
  expect(titles[5].trim()).toBe("Pentatônica para iniciantes");

  // The card is a list item; "Ver plano" is its link (#59 A).
  const card = page.locator("#gallery_plans > li").filter({ has: page.locator("#gallery-plan-link-pentatonic-starter") });
  await expect(card.locator("[data-role=title]")).toHaveText("Pentatônica para iniciantes");
  await expect(card.locator("[data-role=author]")).toHaveText("Do time");
  await expect(card.locator("[data-role=level]")).not.toBeEmpty();
  await expect(card.locator("[data-role=topics] li").first()).toBeVisible();
  await expect(card.locator("[data-role=totals]")).toHaveText("4 dias · 1h 20 por semana");
});

test("signed out visitors are sent to sign in", async ({ page }) => {
  await page.goto("/gallery");
  await expect(page).not.toHaveURL(/\/gallery$/);
  await expect(page.locator("#gallery-heading")).toHaveCount(0);
  await expect(page.locator("#gallery_plans")).toHaveCount(0);
});

test("with no plans loaded a distinct message shows", async ({ page }) => {
  await signInFresh(page);
  await page.goto("/gallery");
  await expect(page.locator("#gallery-empty")).toBeVisible();
  await expect(page.locator("#gallery_plans > li")).toHaveCount(0);
  await expect(page.locator("#gallery-no-results")).toHaveCount(0);
});
