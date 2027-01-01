import { test, expect, type Page } from "@playwright/test";
import { signIn } from "../support/auth";
import { installFakePlayer } from "../support/clip_player";
import { installFakeMicrophone } from "../support/microphone";
import { AUDIO_HOST, installPlayableHost } from "../support/audio";
import { deleteAllPlans, loadStarterPlans, openGallery, publishPlan } from "../support/gallery";
import { TUESDAY_NOON, openPractice, seedPlan, signInFresh, tempoEntries, timerSeconds, todayWeekday, waitForKeptWeek } from "../support/practice";
import { fillExercise, openNewExercise, saveExercise } from "../support/exercises";

// 069 US1 (SC-004): what a Free account copies arrives whole and is practised as on Pro: region,
// shape and marks drawn, every tablature variation switchable, backing audio played at normal speed.
// Gallery data is global, so run serially.
test.describe.configure({ mode: "serial" });
test.use({ locale: "en-US", timezoneId: "America/Sao_Paulo" });

const CAGED = {
  mode: "scale",
  root: 0,
  scale: "major",
  chord: "major",
  chord_root: 0,
  extras: [],
  highlights: [0],
  strings: [true, true, true, true, true, true],
  label: "interval",
  mirrored: false,
  region: { kind: "caged", from: 0, to: 17, shape: "E", position: 2 },
  marks: [],
  name: "",
};

const VARIATIONS = [
  { label: "Ascending", notes: [[6, 1, 5, null]] },
  { label: "Descending", notes: [[5, 1, 7, null]] },
  { label: "Legato", notes: [[4, 1, 9, null]] },
];

async function setTier(page: Page, tier: "free" | "pro") {
  const csrf = (await page.locator("meta[name='csrf-token']").getAttribute("content")) ?? "";
  const response = await page.request.post("/__test__/tier", { form: { tier, _csrf_token: csrf } });
  expect([200, 204]).toContain(response.status());
}

function persona(label: string, name: string) {
  const id = `${Date.now()}-${Math.random().toString(36).slice(2, 8)}`;
  return { sub: `pro-tools-${label}-${id}`, email: `pro-tools-${label}-${id}@example.com`, name };
}

test.beforeEach(async ({ request }) => {
  await deleteAllPlans(request);
  await loadStarterPlans(request);
});

test("a Free account copies a plan with Pro material and practises it whole", async ({ browser, page }) => {
  const title = `Pro material ${Date.now()}`;

  const authorContext = await browser.newContext({ locale: "en-US", timezoneId: "America/Sao_Paulo" });
  const author = await authorContext.newPage();
  await signIn(author, persona("a", "Ana Souza"));
  await setTier(author, "pro");
  const planId = await seedPlan(author, [
    {
      day: 2,
      count: 1,
      duration_minutes: 10,
      audio: [{ url: `${AUDIO_HOST}/track.wav`, start: 0, end: 2, name: "Backing A", kind: "backing" }],
      tablatures: VARIATIONS,
      fretboard: CAGED,
    },
  ]);
  await publishPlan(author, planId, { title });

  await page.clock.install({ time: TUESDAY_NOON });
  await installPlayableHost(page);
  await signIn(page, persona("b", "Bruno Lima"));
  await setTier(page, "free");

  await openGallery(page, `?source=community&q=${encodeURIComponent(title)}`);
  await page.locator("#gallery_plans > li a").click();
  await page.locator("#gallery-copy").click();
  await page.locator("#gallery-copy-yes").click();
  await expect(page).toHaveURL(/\/practice$/);
  await openPractice(page);

  // The region and the shape are drawn.
  await expect(page.locator("#practice-material #practice-fretboard-host")).toBeVisible();
  await expect(page.locator("#practice-fretboard")).toHaveAttribute("role", "img");
  await expect(page.locator("#practice-fretboard-frets")).not.toHaveText(/0–17/);

  // Every tablature variation switches.
  const tabs = page.locator("#practice-tablature-switcher [role=tab]");
  await expect(tabs).toHaveCount(3);
  for (const index of [1, 2, 0]) {
    await tabs.nth(index).click();
    await expect(tabs.nth(index)).toHaveAttribute("aria-selected", "true");
  }

  // The backing audio plays at normal speed.
  await expect(page.locator("#practice-audio-list li")).toHaveCount(1);
  await expect(page.locator("#practice-audio-speed-1")).toHaveAttribute("aria-pressed", "true");
  await page.locator("#practice-audio-play").click();
  await expect(page.locator("#practice-audio-play")).toHaveAttribute("aria-pressed", "true");

  await authorContext.close();
});

// 069 US3 (SC-001, SC-011): on Free the clip speed, the audio speed and the Note Reader stay in
// place, marked "Pro"; choosing one explains in place and the rest of the block works.
test.describe("a Free account choosing a Pro tool while practising", () => {
  const CLIP = { video_id: "dQw4w9WgXcQ", start: 135, end: 165, name: "Solo intro", loop: false };

  async function seedAsPro(page: Page, groups: Parameters<typeof seedPlan>[1]) {
    await setTier(page, "pro");
    await seedPlan(page, groups);
    await setTier(page, "free");
  }

  test.beforeEach(async ({ page }) => {
    await page.clock.install({ time: TUESDAY_NOON });
    await installPlayableHost(page);
    await installFakePlayer(page);
    await signInFresh(page);
  });

  test("clip speed keeps 1× and explains; playback goes on", async ({ page }) => {
    await seedAsPro(page, [{ day: 2, count: 1, duration_minutes: 10, clips: [CLIP] }]);
    await openPractice(page);
    await expect(page.locator("#practice-player")).toHaveAttribute("data-status", "ready");

    await expect(page.locator("#practice-player-pro-tag")).toHaveText("Pro");
    await page.locator("#practice-player-play").click();
    await page.locator("#practice-player-speed-0\\.5").click();
    await expect(page.locator("#pro-explanation")).toHaveAttribute("data-capability", "clip_speed");
    await expect(page.locator("#practice-player-speed-1")).toHaveAttribute("aria-pressed", "true");
    await expect(page.locator("#practice-player")).toHaveAttribute("data-status", "playing");
  });

  test("audio speed keeps 1× and explains; playback goes on", async ({ page }) => {
    await seedAsPro(page, [{ day: 2, count: 1, duration_minutes: 10, audio: [{ url: `${AUDIO_HOST}/track.wav`, start: 0, end: 2, name: "Backing A" }] }]);
    await openPractice(page);

    await expect(page.locator("#practice-audio-pro-tag")).toHaveText("Pro");
    await page.locator("#practice-audio-play").click();
    await page.locator("#practice-audio-speed-0_75").click();
    await expect(page.locator("#pro-explanation")).toHaveAttribute("data-capability", "audio_speed");
    await expect(page.locator("#practice-audio-speed-1")).toHaveAttribute("aria-pressed", "true");
    await expect(page.locator("#practice-audio-play")).toHaveAttribute("aria-pressed", "true");
  });

  test("Note Reader well is marked Pro, explains on Start and asks for no microphone", async ({ page }) => {
    await seedAsPro(page, [{ day: 2, count: 1, duration_minutes: 10, tools: ["metronome", "note_reader"] }]);
    let microphoneAsked = false;
    await page.exposeFunction("__microphoneAsked", () => (microphoneAsked = true));
    await page.addInitScript(() => {
      const devices = navigator.mediaDevices;
      if (devices) devices.getUserMedia = async () => ((window as unknown as { __microphoneAsked(): void }).__microphoneAsked(), Promise.reject(new DOMException("no", "NotAllowedError")));
    });
    await openPractice(page);

    await expect(page.locator("#pro-tag-note_reader")).toHaveText("Pro");
    await page.locator("#note-reader-allow, #note-reader-start").first().click();
    await expect(page.locator("#pro-explanation")).toHaveAttribute("data-capability", "note_reader");
    expect(microphoneAsked).toBe(false);
    // The rest of the block works.
    await page.locator("#metronome-toggle").click();
    await expect(page.locator("#practice-engine")).toHaveAttribute("data-metronome", "on");
  });

  test("a Pro account sees no mark and no explanation", async ({ page }) => {
    await setTier(page, "pro");
    await seedPlan(page, [{ day: 2, count: 1, duration_minutes: 10, clips: [CLIP], audio: [{ url: `${AUDIO_HOST}/track.wav`, start: 0, end: 2, name: "Backing A" }], tools: ["metronome", "note_reader"] }]);
    await openPractice(page);
    await expect(page.locator("#practice-player")).toHaveAttribute("data-status", "ready");
    for (const id of ["#practice-player-pro-tag", "#practice-audio-pro-tag", "#pro-tag-note_reader", "#pro-tag-speed_trainer"]) {
      await expect(page.locator(id)).toHaveCount(0);
    }
    await page.locator("#practice-player-speed-0\\.5").click();
    await expect(page.locator("#pro-explanation")).toHaveCount(0);
  });
});

// 069 US5 (SC-007): the free daily loop carries no mark and no explanation. On Free a full session
// (timer, fixed metronome, tuner, clip loop at 1×, tempo log, tablature variations), a look at the
// scale and chord diagrams and publishing a plan never show a "Pro" tag outside the Pro controls
// (clip speed, speed trainer) and never open `#pro-explanation`.
test.describe("the free daily loop on a Free account", () => {
  const CLIP = { video_id: "dQw4w9WgXcQ", start: 135, end: 165, name: "Solo intro", loop: false };
  const WHOLE_NECK = { ...CAGED, region: { kind: "whole", from: 0, to: 17, shape: "E", position: 1 } };
  const CHORD = { ...WHOLE_NECK, mode: "chord", chord: "minor", chord_root: 9 };
  // The only controls a Free account sees marked here: the clip speed and the speed trainer.
  const PRO_TAGS = ["practice-player-pro-tag", "pro-tag-speed_trainer"];

  /** The ids of the "Pro" tags a person can see. */
  async function proTagIds(page: Page): Promise<string[]> {
    return page.locator(".tag").evaluateAll((tags) =>
      tags
        .filter((tag) => (tag.textContent ?? "").trim() === "Pro" && tag.checkVisibility())
        .map((tag) => tag.id)
        .sort(),
    );
  }

  test.beforeEach(async ({ page }) => {
    await page.addInitScript(() => localStorage.setItem("fretmonk:tuner:explained", "1"));
    await installFakeMicrophone(page, { frequency: 82.41 });
    await page.clock.install({ time: TUESDAY_NOON });
    await page.clock.resume();
    await installFakePlayer(page);
    await signInFresh(page);
  });

  test("a full session shows no Pro tag on its controls and no explanation", async ({ page }) => {
    await setTier(page, "pro");
    await seedPlan(page, [
      {
        day: 2,
        count: 1,
        duration_minutes: 10,
        tools: ["metronome", "tuner", "recorder"],
        clips: [CLIP],
        tablatures: VARIATIONS,
        fretboard: WHOLE_NECK,
      },
    ]);
    await setTier(page, "free");
    await openPractice(page);
    await expect(page.locator("#practice-player")).toHaveAttribute("data-status", "ready");

    // Timer.
    await page.locator("#practice-start").click();
    await expect(page.locator("#practice-pause")).toBeVisible();
    const before = await timerSeconds(page);
    await page.clock.runFor(3_000);
    await expect.poll(() => timerSeconds(page)).toBeLessThan(before);

    // Fixed metronome, then the tempo log.
    await page.locator("#metronome-toggle").click();
    await expect(page.locator("#practice-engine")).toHaveAttribute("data-metronome", "on");
    await expect(page.locator("#practice-engine")).toHaveAttribute("data-metronome-mode", "fixed");
    await page.locator("#tempo-log-add").click();
    await expect(page.locator("#tempo-log-list > li")).toHaveCount(1);

    // Tuner.
    await page.locator("#tuner-start").click();
    await expect(page.locator("#tuner")).toHaveAttribute("data-phase", "listening");

    // Clip: play, loop on and off, at 1×.
    await page.locator("#practice-player-play").click();
    await expect(page.locator("#practice-player")).toHaveAttribute("data-status", "playing");
    await page.locator("#practice-player-loop").click();
    await expect(page.locator("#practice-player-loop")).toHaveAttribute("aria-pressed", "true");
    await page.locator("#practice-player-loop").click();
    await expect(page.locator("#practice-player-loop")).toHaveAttribute("aria-pressed", "false");
    await expect(page.locator("#practice-player-speed-1")).toHaveAttribute("aria-pressed", "true");

    // Tablature variations switch.
    const tabs = page.locator("#practice-tablature-switcher [role=tab]");
    await expect(tabs).toHaveCount(3);
    for (const index of [1, 2, 0]) {
      await tabs.nth(index).click();
      await expect(tabs.nth(index)).toHaveAttribute("aria-selected", "true");
    }

    // No Pro tag outside the two Pro controls, none inside the free tools, no explanation.
    expect(await proTagIds(page)).toEqual(PRO_TAGS);
    for (const free of ["#practice-focus", "#tuner", "#tempo-log", "#practice-tablature-switcher", "#practice-tool-recorder"]) {
      await expect(page.locator(`${free} .tag`).filter({ hasText: /^Pro$/ })).toHaveCount(0);
    }
    await expect(page.locator("#pro-explanation")).toHaveCount(0);
  });

  test("scale and chord diagrams are viewed and a plan is published", async ({ page }) => {
    const title = `Free daily loop ${Date.now()}`;
    await setTier(page, "pro");
    const planId = await seedPlan(page, [
      { day: 2, count: 1, duration_minutes: 10, fretboard: WHOLE_NECK },
      { day: 3, count: 1, duration_minutes: 10, fretboard: CHORD },
    ]);
    await setTier(page, "free");

    await openPractice(page);
    await expect(page.locator("#practice-material #practice-fretboard-host")).toBeVisible();
    await expect(page.locator("#practice-fretboard")).toHaveAttribute("role", "img");
    expect(await proTagIds(page)).toEqual([]);
    await expect(page.locator("#pro-explanation")).toHaveCount(0);

    // Publishing is the same on Free: the form, the preview and the confirmation, with no Pro mark.
    await publishPlan(page, planId, { title });
    expect(await proTagIds(page)).toEqual([]);
    await expect(page.locator("#pro-explanation")).toHaveCount(0);
  });
});

// 069 US6 (FR-016, FR-017, FR-018, SC-008, SC-009): a change of tier never interrupts a session in
// progress, shows on the next load only, and loses nothing.
test.describe("a change of tier", () => {
  test("a session started as Pro goes on unlocked when the account turns Free, and shows the marks on the next load", async ({ page }) => {
    await page.clock.install({ time: TUESDAY_NOON });
    await installPlayableHost(page);
    await signInFresh(page);
    await setTier(page, "pro");
    await seedPlan(page, [{ day: 2, count: 1, duration_minutes: 10, start_bpm: 80, target_bpm: 100, tools: ["metronome", "note_reader"] }]);
    await openPractice(page);
    await expect(page.locator("#pro-tag-speed_trainer")).toHaveCount(0);

    // A trainer run starts on Pro.
    await page.locator("#metronome-mode-trainer").check();
    await page.locator("#metronome-toggle").click();
    await expect(page.locator("#practice-engine")).toHaveAttribute("data-metronome", "on");
    await expect(page.locator("#practice-engine")).toHaveAttribute("data-metronome-mode", "trainer");

    // The account turns Free under the open session: nothing in it changes, facts are still recorded.
    await setTier(page, "free");
    await page.clock.runFor(2_000);
    await expect(page.locator("#practice-engine")).toHaveAttribute("data-metronome", "on");
    await expect(page.locator("#practice-engine")).toHaveAttribute("data-metronome-mode", "trainer");
    await expect(page.locator("#pro-tag-speed_trainer")).toHaveCount(0);
    await expect(page.locator("#pro-explanation")).toHaveCount(0);
    await page.locator("#tempo-log-add").click();
    await expect.poll(async () => (await tempoEntries(page)).filter((entry) => !entry.deleted).length).toBe(1);

    // The next load marks the tools.
    await openPractice(page);
    await expect(page.locator("#pro-tag-speed_trainer")).toHaveText("Pro");
    await expect(page.locator("#pro-tag-note_reader")).toHaveText("Pro");
    await expect(page.locator("#metronome-mode-trainer")).toHaveAttribute("data-pro-locked", "true");

    // Back to Pro: the marks go on the next load and the trainer is chosen without a refusal.
    await setTier(page, "pro");
    await openPractice(page);
    await expect(page.locator("#pro-tag-speed_trainer")).toHaveCount(0);
    await expect(page.locator("#pro-tag-note_reader")).toHaveCount(0);
    await page.locator("#metronome-mode-trainer").check();
    await expect(page.locator("#practice-engine")).toHaveAttribute("data-metronome-mode", "trainer");
    await expect(page.locator("#pro-explanation")).toHaveCount(0);
  });

  test("an exercise with Pro material keeps it Free and is editable again on Pro", async ({ page }) => {
    await installPlayableHost(page);
    await signInFresh(page);
    await setTier(page, "pro");
    await openNewExercise(page);
    await fillExercise(page, { name: "Material que fica" });
    await page.locator("#audio_url").fill(`${AUDIO_HOST}/one.wav`);
    await page.locator("#audio_name").fill("Um");
    await page.locator("#add-audio").click();
    await expect(page.locator(".audio-row")).toHaveCount(1);
    await saveExercise(page);

    // Free: the entry is shown, the Add is marked and explains, nothing is added.
    await setTier(page, "free");
    await page.reload();
    await expect(page.locator(".phx-connected")).toBeVisible();
    await expect(page.locator(".audio-row .audio-name")).toHaveText(["Um"]);
    await expect(page.locator("#add-audio-pro-tag")).toHaveText("Pro");
    await page.locator("#audio_url").fill(`${AUDIO_HOST}/two.wav`);
    await page.locator("#add-audio").click();
    await expect(page.locator("#pro-explanation")).toBeVisible();
    await expect(page.locator(".audio-row")).toHaveCount(1);

    // Pro again: the same entry, no mark, and the editor adds.
    await setTier(page, "pro");
    await page.reload();
    await expect(page.locator(".phx-connected")).toBeVisible();
    await expect(page.locator(".audio-row .audio-name")).toHaveText(["Um"]);
    await expect(page.locator("[id$='-pro-tag']")).toHaveCount(0);
    await page.locator("#audio_url").fill(`${AUDIO_HOST}/two.wav`);
    await page.locator("#audio_name").fill("Dois");
    await page.locator("#add-audio").click();
    await expect(page.locator(".audio-row")).toHaveCount(2);
    await saveExercise(page);
    await page.reload();
    await expect(page.locator(".audio-row .audio-name")).toHaveText(["Um", "Dois"]);
  });

  test("offline, the kept week of a Free account still marks the Pro tools and explains", async ({ page, context }) => {
    await signInFresh(page);
    await setTier(page, "pro");
    await seedPlan(page, [{ day: todayWeekday(), count: 1, duration_minutes: 5, start_bpm: 80, target_bpm: 100, tools: ["metronome", "note_reader"] }]);
    await setTier(page, "free");
    await openPractice(page);
    await waitForKeptWeek(page);

    await context.setOffline(true);
    await page.goto("/practice");
    await expect(page.locator("#practice-offline-root")).toHaveAttribute("data-view", "session");
    await expect(page.locator("#pro-tag-speed_trainer")).toHaveText("Pro");
    await expect(page.locator("#pro-tag-note_reader")).toHaveText("Pro");
    await page.locator("#metronome-mode-trainer").click();
    await expect(page.locator("#pro-explanation")).toHaveAttribute("data-capability", "speed_trainer");
    await expect(page.locator("#practice-offline-root")).toHaveAttribute("data-metronome-mode", "fixed");
    await context.setOffline(false);
  });
});

// 069 (FR-003, FR-020, Principle V): the marks and the explanation work without a pointer. The Pro tag
// is text, a marked control stays focusable and named by its tag, the explanation is a polite status in
// the flow that Escape closes, and nothing traps focus.
test.describe("Pro tools accessibility on a Free account", () => {
  async function expectNoTrap(page: Page) {
    await page.keyboard.press("Tab");
    await page.keyboard.press("Tab");
    const inside = await page.evaluate(() => document.getElementById("pro-explanation")?.contains(document.activeElement) ?? false);
    expect(inside, "focus left the explanation").toBe(false);
  }

  test("practice: tags are text, controls are described by them, the explanation opens by keyboard and Escape closes it", async ({ page }) => {
    await page.clock.install({ time: TUESDAY_NOON });
    await signInFresh(page);
    await setTier(page, "pro");
    await seedPlan(page, [{ day: 2, count: 1, duration_minutes: 10, tools: ["metronome", "note_reader"] }]);
    await setTier(page, "free");
    await openPractice(page);

    for (const tag of ["#pro-tag-speed_trainer", "#pro-tag-note_reader"]) {
      await expect(page.locator(tag)).toHaveText("Pro");
      await expect(page.locator(tag)).not.toHaveAttribute("aria-hidden", "true");
    }
    await expect(page.locator("#metronome-mode-trainer")).toHaveAttribute("aria-describedby", "pro-tag-speed_trainer");
    await expect(page.locator("#note-reader-allow, #note-reader-start").first()).toHaveAttribute("aria-describedby", "pro-tag-note_reader");

    // The Note Reader start control: focusable, opened with the keyboard, never takes focus away.
    const start = page.locator("#note-reader-allow, #note-reader-start").first();
    await start.focus();
    await expect(start).toBeFocused();
    await page.keyboard.press("Enter");
    const explanation = page.locator("#pro-explanation");
    await expect(explanation).toBeVisible();
    await expect(explanation).toHaveAttribute("role", "status");
    await expect(start).toBeFocused();
    await expect(page.locator("#pro-explanation-close")).toHaveAccessibleName(/.+/);

    await page.keyboard.press("Escape");
    await expect(explanation).toHaveCount(0);
    await expect(start).toBeFocused();

    // No trap: Tab walks through the close button and out of the explanation.
    await page.keyboard.press("Enter");
    await expect(explanation).toBeVisible();
    await expectNoTrap(page);

    // The speed trainer radio explains from the keyboard too, and stays on Fixed.
    await page.locator("#metronome-mode-fixed").focus();
    await page.keyboard.press("ArrowRight");
    await expect(page.locator("#pro-explanation")).toHaveAttribute("data-capability", "speed_trainer");
    await expect(page.locator("#metronome-mode-fixed")).toBeChecked();
  });

  test("editor: the audio Add carries the tag in its name and the explanation closes on Escape without a trap", async ({ page }) => {
    await signInFresh(page);
    await setTier(page, "free");
    await openNewExercise(page);

    await expect(page.locator("#add-audio #add-audio-pro-tag")).toHaveText("Pro");
    await expect(page.locator("#add-audio")).toHaveAccessibleName(/Pro/);
    await page.locator("#add-audio").focus();
    await page.keyboard.press("Enter");
    const explanation = page.locator("#pro-explanation");
    await expect(explanation).toHaveAttribute("role", "status");
    await expect(page.locator("#add-audio")).toBeFocused();
    await page.keyboard.press("Escape");
    await expect(explanation).toHaveCount(0);
    await page.keyboard.press("Enter");
    await expect(explanation).toBeVisible();
    await expectNoTrap(page);
  });

  test("plan: the Note Reader chip is described by its tag and explains without changing the block", async ({ page }) => {
    await signInFresh(page);
    await setTier(page, "free");
    await seedPlan(page, [{ day: 2, count: 1, duration_minutes: 15 }], { name: "Pro a11y", active: true });
    await page.goto("/plan");
    await page.locator("#day-2 .plan-block-select").first().click();

    const chip = page.locator("#block-note_reader");
    await expect(page.locator("#block-note_reader-pro-tag")).toHaveText("Pro");
    await chip.focus();
    await expect(chip).toBeFocused();
    await page.keyboard.press("Enter");
    await expect(page.locator("#pro-explanation")).toHaveAttribute("role", "status");
    await expect(chip).toHaveAttribute("aria-pressed", "false");
    await page.keyboard.press("Escape");
    await expect(page.locator("#pro-explanation")).toHaveCount(0);
    await expect(chip).toBeFocused();
  });

  // The refusal's `role="alert"` and focus move (`pro_notice/1`) are pinned in exercises-pro-material.spec.ts.
});
