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
  await expect(rows.first().locator(".exercise-row-meta")).toHaveText(/Equipe Fretmonk/);
  await expect(rows.first().locator(".origin-tag")).toHaveText(/Modelo/);
  await expect(page.locator("#exercises-mine-empty")).toBeVisible();
  await expect(page.locator("#exercises-empty")).toHaveCount(0);
  await expect(page.locator("#exercises-count")).toContainText(/\d+ exercícios?: 0 seus, \d+ modelos?/);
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
  await expect(page.locator("#exercises-count")).toContainText(/^\s*2 exercícios: 0 seus, 2 modelos/);

  await page.locator("#category-chip-theory").click();
  await expect(page.locator("#exercises li")).toHaveCount(1);
  await expect(page.locator("#exercises-count")).toContainText(/^\s*1 exercício: 0 seus, 1 modelo/);
});
