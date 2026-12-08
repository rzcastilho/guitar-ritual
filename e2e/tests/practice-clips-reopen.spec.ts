import { test, expect } from "@playwright/test";
import { addClip, LINK_FORMS } from "../support/clips";
import { fillExercise, openNewExercise, saveExercise } from "../support/exercises";
import { addFromLibrary, createPlanBoard } from "../support/plans";
import { appRequests, installFakePlayer } from "../support/clip_player";
import { TUESDAY_NOON, openPractice, signInFresh } from "../support/practice";

// US6 (007): material saved elsewhere shows on the next opening; focus changes ask nothing.

test.use({ timezoneId: "America/Sao_Paulo" });

test("edited and removed clips show after reloading Practice; no section when none remain", async ({ page, context }) => {
  await page.clock.install({ time: TUESDAY_NOON });
  await installFakePlayer(page);
  await signInFresh(page);

  await openNewExercise(page);
  await fillExercise(page, { name: "Reopen me" });
  await addClip(page, { url: LINK_FORMS[0], end: "1:00", name: "First" });
  await addClip(page, { url: LINK_FORMS[0], end: "0:30", name: "Second" });
  await saveExercise(page);
  const editorUrl = page.url();

  await createPlanBoard(page);
  await page.locator("#day-2-select").click();
  await addFromLibrary(page, "Reopen me");

  await openPractice(page);
  await expect(page.locator("#practice-clips li")).toHaveCount(2);
  await expect(page.locator("#practice-player-loop")).toHaveAttribute("aria-pressed", "false");

  // A second page edits the first clip (loop on) and removes the second.
  const other = await context.newPage();
  await other.goto(editorUrl);
  await expect(other.locator(".phx-connected")).toBeVisible();
  await other.locator(".clip-row input[type=checkbox][name$='[loop]']").first().check();
  await other.locator(".clip-row").nth(1).locator(".clip-remove").click();
  await saveExercise(other);

  // Until reopened, nothing changes.
  await expect(page.locator("#practice-clips li")).toHaveCount(2);

  await openPractice(page);
  await expect(page.locator("#practice-clips li")).toHaveCount(1);
  await expect(page.locator("#practice-player-loop")).toHaveAttribute("aria-pressed", "true");

  // Removing the last clip leaves no section at all.
  await other.reload();
  await expect(other.locator(".phx-connected")).toBeVisible();
  await other.locator(".clip-row").first().locator(".clip-remove").click();
  await saveExercise(other);

  await openPractice(page);
  await expect(page.locator("#practice-material")).toBeHidden();
});

test("changing the focused block asks the server for nothing", async ({ page }) => {
  await page.clock.install({ time: TUESDAY_NOON });
  await installFakePlayer(page);
  await signInFresh(page);

  await openNewExercise(page);
  await fillExercise(page, { name: "Quiet focus" });
  await addClip(page, { url: LINK_FORMS[0], end: "1:00", name: "Only" });
  await saveExercise(page);
  await createPlanBoard(page);
  await page.locator("#day-2-select").click();
  await addFromLibrary(page, "Quiet focus");
  await addFromLibrary(page, "Quiet focus");

  await openPractice(page);
  await expect(page.locator("#practice-clips li")).toHaveCount(1);

  const events: string[] = [];
  page.on("websocket", (ws) => {
    ws.on("framesent", (frame) => {
      const payload = String(frame.payload);
      if (payload.includes('"event"')) events.push(payload);
    });
  });
  const requests = appRequests(page);

  await page.locator("button[id^=practice-block-]").nth(1).click();
  await page.locator("button[id^=practice-block-]").first().click();
  await expect(page.locator("#practice-clips li")).toHaveCount(1);

  expect(events.filter((e) => /"event":"(load|load_day)"|clips/.test(e))).toEqual([]);
  // Practice facts (timer, block progress) are the engine's own; the clips add no request.
  expect(requests.filter((r) => r !== "POST /practice/facts")).toEqual([]);
});
