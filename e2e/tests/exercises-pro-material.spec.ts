import { test, expect, type Page } from "@playwright/test";
import { AUDIO_HOST, installPlayableHost } from "../support/audio";
import { createExercise, fillExercise, openNewExercise, saveExercise, signInFresh } from "../support/exercises";
import { audioItem, customizeTemplate, diagram, loadTemplates, openLibrary, template, variation } from "../support/templates";

// 069 US1 (FR-006, FR-013): a Free account that customizes a team template receives its Pro
// material (audio, region, tablature variations) displayed in the editor.
// 069 US2 (FR-008 … FR-010): on Free a save that keeps the Pro parts as stored goes through, a
// removal is allowed, and a change is refused as a whole with the typed text kept.

async function setTier(page: Page, tier: "free" | "pro") {
  const csrf = (await page.locator("meta[name='csrf-token']").getAttribute("content")) ?? "";
  const response = await page.request.post("/__test__/tier", { form: { tier, _csrf_token: csrf } });
  expect([200, 204]).toContain(response.status());
}

test.describe("069 exercise Pro material", () => {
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
  test("a Free save keeps or removes Pro audio and refuses a change as a whole", async ({ page }) => {
    await installPlayableHost(page);
    await signInFresh(page);
    await setTier(page, "pro");

    // An exercise with Pro material, made while the account was Pro.
    await openNewExercise(page);
    await fillExercise(page, { name: "Com audio" });
    for (const [url, name] of [
      [`${AUDIO_HOST}/one.wav`, "Um"],
      [`${AUDIO_HOST}/two.wav`, "Dois"],
      [`${AUDIO_HOST}/three.wav`, "Tres"],
    ]) {
      await page.locator("#audio_url").fill(url);
      await page.locator("#audio_name").fill(name);
      await page.locator("#add-audio").click();
    }
    await expect(page.locator(".audio-row")).toHaveCount(3);
    await saveExercise(page);

    // The form is open on a Pro mount; the stored tier changes under it (a stale form).
    await setTier(page, "free");

    // Instructions only: stored, audio identical.
    await page.locator("#exercise_instructions").fill("So as instrucoes");
    await saveExercise(page);
    await expect(page.locator("#pro-notice")).toHaveCount(0);
    await page.reload();
    await expect(page.locator(".audio-row")).toHaveCount(3);
    await expect(page.locator("#exercise_instructions")).toHaveValue("So as instrucoes");

    // Removing an entry is allowed; the others are unchanged.
    await page.locator(".audio-row").first().locator(".audio-remove").click();
    await saveExercise(page);
    await page.reload();
    await expect(page.locator(".audio-row .audio-name")).toHaveText(["Dois", "Tres"]);

    // A change is refused whole: nothing stored, the typed text kept, the refusal announced.
    await setTier(page, "pro");
    await page.reload();
    await expect(page.locator(".phx-connected")).toBeVisible();
    await setTier(page, "free");
    await fillExercise(page, { name: "Nome digitado", instructions: "Texto digitado" });
    await page.locator(".audio-row").first().locator("button[id^='audio-kind-']").click();
    await page.locator("#save-exercise").click();

    await expect(page.locator("#pro-notice")).toBeVisible();
    await expect(page.locator("#pro-notice")).toHaveAttribute("role", "alert");
    await expect(page.locator("#pro-notice")).toBeFocused();
    await expect(page.locator("#exercise_name")).toHaveValue("Nome digitado");
    await expect(page.locator("#exercise_instructions")).toHaveValue("Texto digitado");

    await page.reload();
    await expect(page.locator("#exercise_name")).toHaveValue("Com audio");
    await expect(page.locator("#exercise_instructions")).toHaveValue("So as instrucoes");
  });

  test("US4: on Free the audio Add is marked Pro, explains and adds nothing", async ({ page }) => {
    await installPlayableHost(page);
    await signInFresh(page);
    await setTier(page, "free");
    await openNewExercise(page);

    await expect(page.locator("#add-audio-pro-tag")).toHaveText("Pro");
    await page.locator("#audio_url").fill(`${AUDIO_HOST}/one.wav`);
    await page.locator("#add-audio").click();

    await expect(page.locator("#pro-explanation")).toBeVisible();
    await expect(page.locator("#pro-explanation")).toHaveAttribute("role", "status");
    await expect(page.locator("#add-audio")).toBeFocused();
    await expect(page.locator(".audio-row")).toHaveCount(0);

    // Enter in a field of the add form is refused the same way.
    await page.locator("#pro-explanation-close").click();
    await expect(page.locator("#pro-explanation")).toHaveCount(0);
    await page.locator("#audio_url").press("Enter");
    await expect(page.locator("#pro-explanation")).toBeVisible();
    await expect(page.locator(".audio-row")).toHaveCount(0);

    // The scale and chord tools of the diagram carry no mark on the same page.
    await expect(page.locator("#fretboard-mode-scale-pro-tag")).toHaveCount(0);
  });

  test("US4: on Pro nothing is marked and audio is added", async ({ page }) => {
    await installPlayableHost(page);
    await signInFresh(page);
    await setTier(page, "pro");
    await openNewExercise(page);

    await expect(page.locator("[id$='-pro-tag']")).toHaveCount(0);
    await page.locator("#audio_url").fill(`${AUDIO_HOST}/one.wav`);
    await page.locator("#add-audio").click();
    await expect(page.locator(".audio-row")).toHaveCount(1);
    await expect(page.locator("#pro-explanation")).toHaveCount(0);
  });
});
