import { test, expect, type Page } from "@playwright/test";
import { signInFresh } from "../support/exercises";
import { audioItem, customizeTemplate, diagram, loadTemplates, openLibrary, template, variation } from "../support/templates";

// 069 US1 (FR-006, FR-013): a Free account that customizes a team template receives its Pro
// material (audio, region, tablature variations) displayed in the editor. It loads a template every
// user sees, so it runs in the `templates` project, not beside specs that expect an empty library.

async function setTier(page: Page, tier: "free" | "pro") {
  const csrf = (await page.locator("meta[name='csrf-token']").getAttribute("content")) ?? "";
  const response = await page.request.post("/__test__/tier", { form: { tier, _csrf_token: csrf } });
  expect([200, 204]).toContain(response.status());
}

test.describe("069 template Pro material", () => {
  test("customizing a template on Free opens the editor with its audio, region and variations", async ({ page, request }) => {
    const id = `${Date.now()}-${Math.random().toString(36).slice(2, 8)}`;
    await loadTemplates(request, [
      template(`pro-material-${id}`, `Material Pro ${id}`, {
        audio_items: [audioItem({ name: "Backing um" }), audioItem({ name: "Backing dois", kind: "reference" })],
        tablatures: [variation("Subida"), variation("Descida")],
        fretboard: diagram({ region: { kind: "caged", from: 0, to: 17, shape: "E", position: 2 }, marks: [] }),
      }),
    ]);

    await signInFresh(page);
    await setTier(page, "free");
    await openLibrary(page);
    await page.locator("#exercises-count").waitFor();
    await customizeTemplate(page, id);
    await expect(page.locator(".phx-connected")).toBeVisible();

    await expect(page.locator("#audio-list [id^='audio-row-']")).toHaveCount(2);
    await expect(page.locator("#exercise_fretboard")).toHaveValue(/"kind":"caged"/);
    await expect(page.locator("#exercise_tablatures")).toHaveValue(/Subida[\s\S]*Descida/);
  });
});
