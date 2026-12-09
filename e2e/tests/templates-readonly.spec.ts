import { test, expect } from "@playwright/test";
import { signInFresh } from "../support/exercises";
import { loadTemplates, openLibrary, template } from "../support/templates";

// US2: a template is protected — viewing it offers Customize and Back, never Edit or Delete.

test("opening a template shows a read-only view without Edit or Delete", async ({ page, request }) => {
  const id = `${Date.now()}-${Math.random().toString(36).slice(2, 8)}`;
  await loadTemplates(request, [template(`ro-${id}`, `Somente leitura ${id}`)]);

  await signInFresh(page);
  await openLibrary(page);
  await page.locator("#exercises li", { hasText: id }).locator("a").first().click();

  await expect(page.locator("#template-view")).toBeVisible();
  await expect(page.locator("#template-name")).toContainText(id);
  await expect(page.locator("#template-origin")).toHaveText(/Modelo/);
  await expect(page.locator("#template-instructions")).toContainText("Instruções");
  await expect(page.locator("#template-customize")).toBeVisible();
  await expect(page.locator("#template-back")).toBeVisible();

  await expect(page.locator("#exercise-form")).toHaveCount(0);
  await expect(page.locator("#delete-exercise")).toHaveCount(0);
  await expect(page.getByRole("button", { name: /salvar|excluir|editar/i })).toHaveCount(0);
});

test("the direct editing address of a template shows the read-only view", async ({ page, request }) => {
  const id = `${Date.now()}-${Math.random().toString(36).slice(2, 8)}`;
  await loadTemplates(request, [template(`direct-${id}`, `Endereço direto ${id}`)]);

  await signInFresh(page);
  await openLibrary(page);
  const href = await page.locator("#exercises li", { hasText: id }).locator("a").first().getAttribute("href");

  await page.goto(href ?? "/exercises");
  await expect(page.locator("#template-view")).toBeVisible();
  await expect(page.locator("#exercise-form")).toHaveCount(0);

  await page.locator("#template-back").click();
  await expect(page.locator("#exercises-heading")).toBeVisible();
});

test("a template row in the list has Customize and no delete control", async ({ page, request }) => {
  const id = `${Date.now()}-${Math.random().toString(36).slice(2, 8)}`;
  await loadTemplates(request, [template(`list-${id}`, `Modelo da lista ${id}`)]);

  await signInFresh(page);
  await openLibrary(page);
  const row = page.locator("#exercises li", { hasText: id });
  await expect(row.locator("a[id^='customize-']")).toBeVisible();
  await expect(row.locator("[data-two-press-delete]")).toHaveCount(0);
  await expect(row.locator("button")).toHaveCount(0);
});

