import { test, expect } from "@playwright/test";
import { signInFresh } from "../support/exercises";
import { loadTemplates, openLibrary, template } from "../support/templates";

// US1: a new user sees a ready-to-use library (quickstart § templates).

test("a brand-new user sees the templates, the label and the invitation", async ({ page, request }) => {
  const id = `${Date.now()}-${Math.random().toString(36).slice(2, 8)}`;
  await loadTemplates(request, [
    template(`lib-a-${id}`, `Aquecimento ${id}`, { category: "warm_up" }),
    template(`lib-b-${id}`, `Escala ${id}`, { category: "theory" }),
  ]);

  await signInFresh(page);
  await openLibrary(page);

  const rows = page.locator("#exercises li", { hasText: id });
  await expect(rows).toHaveCount(2);
  await expect(rows.first().locator("[data-role=origin-badge][data-origin=template]")).toHaveText(/Modelo/);
  await expect(page.locator("#exercises-invitation")).toBeVisible();
  await expect(page.locator("#invitation-new-exercise")).toBeVisible();
  await expect(page.locator("#exercises-empty")).toHaveCount(0);
  await expect(page.locator("#exercises-count")).toContainText(/\d+ de \d+/);
});

test("search and filter count include templates", async ({ page, request }) => {
  const id = `${Date.now()}-${Math.random().toString(36).slice(2, 8)}`;
  await loadTemplates(request, [
    template(`cnt-a-${id}`, `Zzcount ${id} um`, { category: "theory" }),
    template(`cnt-b-${id}`, `Zzcount ${id} dois`, { category: "technique" }),
  ]);

  await signInFresh(page);
  await openLibrary(page);

  await page.locator("#exercise-search").fill(`zzcount ${id}`);
  await expect(page.locator("#exercises li")).toHaveCount(2);
  await expect(page.locator("#exercises-count")).toContainText(/^\s*2 de \d+/);

  await page.locator("#exercise-category-filter").selectOption("theory");
  await expect(page.locator("#exercises li")).toHaveCount(1);
  await expect(page.locator("#exercises-count")).toContainText(/^\s*1 de \d+/);
});
