import { test, expect } from "@playwright/test";
import { signInFresh } from "../support/exercises";
import { loadTemplates, openLibrary, openTemplateView, template } from "../support/templates";

// US2: a template is protected — viewing it offers Customize and Back, never Edit or Delete.

test("opening a template shows a read-only view without Edit or Delete", async ({ page, request }) => {
  const id = `${Date.now()}-${Math.random().toString(36).slice(2, 8)}`;
  await loadTemplates(request, [template(`ro-${id}`, `Somente leitura ${id}`)]);

  await signInFresh(page);
  await openLibrary(page);
  await openTemplateView(page, id);

  await expect(page.locator("#template-name")).toContainText(id);
  await expect(page.locator("#template-origin")).toHaveText(/Modelo/);
  await expect(page.locator("#template-instructions")).toContainText("Instruções");
  await expect(page.locator("#template-customize")).toBeVisible();
  await expect(page.locator("#template-back")).toBeVisible();

  // Styled by the design system's classes, not by Tailwind utilities.
  await expect(page.locator("#template-instructions")).toHaveClass("template-instructions");
  await expect(page.locator("#template-back")).toHaveClass(/\bsecondary-link\b/);
  await expect(page.locator(".template-actions")).toBeVisible();
  const utilities = await page
    .locator("#template-view, #template-view *")
    .evaluateAll((els) =>
      els.flatMap((el) => Array.from(el.classList).filter((c) => /^(flex|grid|mt-\d|mb-\d|px-\d|py-\d|gap-\d|space-[xy]-\d|text-(xs|sm|base|lg|xl|2xl|3xl)|font-(bold|semibold|medium)|items-|justify-|whitespace-)/.test(c))),
    );
  expect(utilities).toEqual([]);

  await expect(page.locator("#exercise-form")).toHaveCount(0);
  await expect(page.locator("#delete-exercise")).toHaveCount(0);
  await expect(page.getByRole("button", { name: /salvar|excluir|editar/i })).toHaveCount(0);
});

test("the direct editing address of a template shows the read-only view", async ({ page, request }) => {
  const id = `${Date.now()}-${Math.random().toString(36).slice(2, 8)}`;
  await loadTemplates(request, [template(`direct-${id}`, `Endereço direto ${id}`)]);

  await signInFresh(page);
  await openLibrary(page);
  await openTemplateView(page, id);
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

