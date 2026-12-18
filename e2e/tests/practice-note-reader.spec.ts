import { test, expect, type Page } from "@playwright/test";
import { disconnectMic, installFakeMicrophone, microphoneCalls, setMicFrequency, silenceMic } from "../support/microphone";
import { installFakePlayer } from "../support/clip_player";
import { TUESDAY_NOON, openPractice, practiceItems, seedPlan, signInFresh } from "../support/practice";

// US1: Note Reader shows the note with its octave, the frequency and the cents. The explanation flag is
// set so the "Start" state is reached directly; the explanation flow is covered by US3.

test.use({ timezoneId: "America/Sao_Paulo" });

async function setUp(
  page: Page,
  blocks: Parameters<typeof seedPlan>[1] = [{ day: 2, count: 1, duration_minutes: 5, tools: ["note_reader"] }],
  { explained = true, mic = {} }: { explained?: boolean; mic?: Parameters<typeof installFakeMicrophone>[1] } = {},
) {
  if (explained) await page.addInitScript(() => localStorage.setItem("fretmonk:tuner:explained", "1"));
  await installFakeMicrophone(page, { frequency: 82.41, ...mic });
  await page.clock.install({ time: TUESDAY_NOON });
  await signInFresh(page);
  await seedPlan(page, blocks);
  await openPractice(page);
}

const start = async (page: Page) => {
  await page.locator("#note-reader-start").click();
  await expect(page.locator("#note-reader")).toHaveAttribute("data-phase", "listening");
};

test.describe("pt-BR", () => {
  test.beforeEach(async ({ page }) => setUp(page));

  test("82.41 Hz reads E2 with its frequency, 0 cents and the solfege line", async ({ page }) => {
    await expect(page.locator("#practice-tool-note_reader")).toBeVisible();
    await expect(page.locator("#note-reader-note")).toHaveText("—");
    await start(page);
    await expect(page.locator("#note-reader-note")).toHaveText("E2");
    await expect(page.locator("#note-reader-detail")).toHaveText("82,4 Hz · 0 cents");
    await expect(page.locator("#note-reader-solfege")).toHaveText("Mi 2");
    await expect(page.locator("#note-reader")).toHaveAttribute("data-has-reading", "true");
  });

  test("440 Hz reads A4 and 261.63 Hz reads C4", async ({ page }) => {
    await start(page);
    await setMicFrequency(page, 440);
    await expect(page.locator("#note-reader-note")).toHaveText("A4");
    await expect(page.locator("#note-reader-solfege")).toHaveText("Lá 4");
    await setMicFrequency(page, 261.63);
    await expect(page.locator("#note-reader-note")).toHaveText("C4");
    await expect(page.locator("#note-reader-solfege")).toHaveText("Dó 4");
  });

  test("20 cents above and below A3 read with the sign", async ({ page }) => {
    await start(page);
    await setMicFrequency(page, 220 * Math.pow(2, 20 / 1200));
    await expect(page.locator("#note-reader-note")).toHaveText("A3");
    await expect(page.locator("#note-reader-detail")).toContainText("+20 cents");
    await setMicFrequency(page, 220 * Math.pow(2, -20 / 1200));
    await expect(page.locator("#note-reader-detail")).toContainText("−20 cents");
  });

  test("about 1,175 Hz reads D6", async ({ page }) => {
    await start(page);
    await setMicFrequency(page, 1174.66);
    await expect(page.locator("#note-reader-note")).toHaveText("D6");
  });

  test("silence clears the reading after about a second", async ({ page }) => {
    await start(page);
    await expect(page.locator("#note-reader-note")).toHaveText("E2");
    await silenceMic(page);
    await expect(page.locator("#note-reader")).toHaveAttribute("data-has-reading", "false", { timeout: 4000 });
    await expect(page.locator("#note-reader-note")).toHaveText("—");
    await expect(page.locator("#note-reader-detail")).toHaveText("Toque uma nota");
  });

  test("65 Hz and 1,450 Hz show no note", async ({ page }) => {
    await start(page);
    await expect(page.locator("#note-reader-note")).toHaveText("E2");
    for (const hz of [65, 1450]) {
      await setMicFrequency(page, hz);
      await expect(page.locator("#note-reader-note")).toHaveText("—", { timeout: 4000 });
      await page.waitForTimeout(500);
      await expect(page.locator("#note-reader-note")).toHaveText("—");
      await setMicFrequency(page, 82.41);
      await expect(page.locator("#note-reader-note")).toHaveText("E2");
    }
  });

  test("Stop releases the microphone and moves focus to Start", async ({ page }) => {
    await start(page);
    await expect(page.locator("#note-reader-stop")).toBeFocused();
    await page.locator("#note-reader-stop").click();
    await expect(page.locator("#note-reader")).toHaveAttribute("data-phase", "start");
    await expect(page.locator("#note-reader-start")).toBeFocused();
  });
});

test.describe("en-US", () => {
  test.use({ locale: "en-US" });
  test.beforeEach(async ({ page }) => setUp(page));

  test("shows no solfege line and a dot-separated detail line", async ({ page }) => {
    await start(page);
    await expect(page.locator("#note-reader-note")).toHaveText("E2");
    await expect(page.locator("#note-reader-detail")).toHaveText("82.4 Hz · 0 cents");
    await expect(page.locator("#note-reader-solfege")).toHaveCount(0);
  });
});

test.describe("tunings and blocks without an exercise", () => {
  test.use({ locale: "pt-BR" });

  test("a half-step-down block names notes with flats (second line Mi♭ 2)", async ({ page }) => {
    await setUp(page, [
      { day: 2, count: 1, duration_minutes: 5, tools: ["note_reader"], tablature: { signature: "4/4", measures: 1, notes: [], tuning: "half_step_down" } },
    ]);
    await start(page);
    await setMicFrequency(page, 77.78);
    await expect(page.locator("#note-reader-note")).toHaveText("E♭2");
    await expect(page.locator("#note-reader-solfege")).toHaveText("Mi♭ 2");
  });

  test("a block with no exercise still shows the well and reads with sharps", async ({ page }) => {
    await setUp(page);
    await expect(page.locator("#practice-tool-note_reader")).toBeVisible();
    await start(page);
    await setMicFrequency(page, 77.78);
    await expect(page.locator("#note-reader-note")).toHaveText("D♯2");
  });
});

// US3: the first-use explanation and the microphone permission shared with the tuner and the recorder.
// The flag is not pre-set here, and it is never cleared by a script, so a reload keeps what the page stored.

const FLAG = "fretmonk:tuner:explained";
const flag = (page: Page) => page.evaluate((key) => localStorage.getItem(key), FLAG);

test.describe("US3 explanation", () => {
  test.use({ locale: "pt-BR" });

  test("the explanation shows first and no microphone request is made", async ({ page }) => {
    await setUp(page, undefined, { explained: false });
    await expect(page.locator("#note-reader")).toHaveAttribute("data-phase", "explain");
    await expect(page.locator("#note-reader-explanation")).toBeVisible();
    await expect(page.locator("#note-reader-allow")).toBeVisible();
    await expect(page.locator("#note-reader-note")).toHaveCount(0);
    await expect(page.locator("#note-reader-trail")).toHaveCount(0);
    expect(await microphoneCalls(page)).toBe(0);
    expect(await flag(page)).toBeNull();
  });

  test("Allow stores the flag, listens and moves focus to Stop; a reload offers only Start", async ({ page }) => {
    await setUp(page, undefined, { explained: false });
    await page.locator("#note-reader-allow").click();
    await expect(page.locator("#note-reader")).toHaveAttribute("data-phase", "listening");
    await expect(page.locator("#note-reader-stop")).toBeFocused();
    await expect(page.locator("#note-reader-note")).toHaveText("E2");
    expect(await microphoneCalls(page)).toBe(1);
    expect(await flag(page)).toBe("1");

    await page.reload();
    await expect(page.locator("#note-reader")).toHaveAttribute("data-phase", "start");
    await expect(page.locator("#note-reader-start")).toBeVisible();
    await expect(page.locator("#note-reader-explanation")).toHaveCount(0);
    expect(await microphoneCalls(page)).toBe(0);
  });

  test("accepting in the tuner skips the explanation in Note Reader", async ({ page }) => {
    await setUp(page, [{ day: 2, count: 1, duration_minutes: 5, tools: ["tuner", "note_reader"] }], { explained: false });
    await expect(page.locator("#note-reader")).toHaveAttribute("data-phase", "explain");
    await page.locator("#tuner-allow").click();
    await expect(page.locator("#tuner")).toHaveAttribute("data-phase", "listening");
    await expect(page.locator("#note-reader")).toHaveAttribute("data-phase", "start");
    await expect(page.locator("#note-reader-allow")).toHaveCount(0);
    // Only the tuner's own press opened the microphone.
    expect(await microphoneCalls(page)).toBe(1);
  });

  test("accepting in Note Reader skips the explanation in the tuner", async ({ page }) => {
    await setUp(page, [{ day: 2, count: 1, duration_minutes: 5, tools: ["tuner", "note_reader"] }], { explained: false });
    await expect(page.locator("#tuner")).toHaveAttribute("data-phase", "explain");
    await page.locator("#note-reader-allow").click();
    await expect(page.locator("#note-reader")).toHaveAttribute("data-phase", "listening");
    await expect(page.locator("#tuner")).not.toHaveAttribute("data-phase", "explain");
    await expect(page.locator("#tuner-allow")).toHaveCount(0);
  });

  test("Stop and a block change release the microphone and never restart it", async ({ page }) => {
    await setUp(page, [{ day: 2, count: 2, duration_minutes: 5, tools: ["note_reader"] }], { explained: false });
    await page.locator("#note-reader-allow").click();
    await expect(page.locator("#note-reader")).toHaveAttribute("data-phase", "listening");
    await page.locator("#note-reader-stop").click();
    await expect(page.locator("#note-reader")).toHaveAttribute("data-phase", "start");
    await page.waitForTimeout(500);
    expect(await microphoneCalls(page)).toBe(1);

    await page.locator("#note-reader-start").click();
    await expect(page.locator("#note-reader")).toHaveAttribute("data-phase", "listening");
    await practiceItems(page).nth(1).click();
    await expect(page.locator("#note-reader")).toHaveAttribute("data-phase", "start");
    await page.waitForTimeout(500);
    expect(await microphoneCalls(page)).toBe(2);
  });
});

// US2: the trail of the last 8 stable notes, oldest to newest, and the one-per-note announcement.

const midiHz = (midi: number) => 440 * Math.pow(2, (midi - 69) / 12);
const trailNames = (page: Page) => page.locator("#note-reader-trail li");

/** Sets the pitch and keeps it long enough to be a stable note (150 ms) with a margin. */
async function playNote(page: Page, hz: number, holdMs = 500) {
  await setMicFrequency(page, hz);
  await page.waitForTimeout(holdMs);
}

test.describe("US2 trail", () => {
  test.use({ locale: "pt-BR" });
  test.beforeEach(async ({ page }) => setUp(page, [{ day: 2, count: 2, duration_minutes: 5, tools: ["note_reader"] }]));

  test("is present and empty on start, with its label", async ({ page }) => {
    await expect(page.locator("ol#note-reader-trail")).toHaveAttribute("aria-label", "Notas tocadas");
    await expect(trailNames(page)).toHaveCount(0);
    await start(page);
    await expect(page.locator("ol#note-reader-trail")).toBeVisible();
  });

  test("holds A2, B2, A2 and keeps all three", async ({ page }) => {
    await start(page);
    await expect(trailNames(page)).toHaveText(["E2"], { timeout: 4000 });
    await playNote(page, 110);
    await playNote(page, 123.47);
    await playNote(page, 110);
    await expect(trailNames(page)).toHaveText(["E2", "A2", "B2", "A2"]);
  });

  test("a slide adds no passing notes", async ({ page }) => {
    await start(page);
    await expect(trailNames(page)).toHaveText(["E2"], { timeout: 4000 });
    await playNote(page, 110);
    // Passing notes of about 40 ms each, then the landing note.
    for (const midi of [46, 47, 48, 49, 50]) await playNote(page, midiHz(midi), 40);
    await playNote(page, midiHz(51), 600);
    await expect(trailNames(page)).toHaveText(["E2", "A2", "D♯3"]);
  });

  test("A2 then A3 adds both", async ({ page }) => {
    await start(page);
    await expect(trailNames(page)).toHaveText(["E2"], { timeout: 4000 });
    await playNote(page, 110);
    await playNote(page, 220);
    await expect(trailNames(page)).toHaveText(["E2", "A2", "A3"]);
  });

  test("a note played again after silence is not repeated", async ({ page }) => {
    await start(page);
    await expect(trailNames(page)).toHaveText(["E2"], { timeout: 4000 });
    await silenceMic(page);
    await page.waitForTimeout(300);
    await setMicFrequency(page, 82.41);
    await page.waitForTimeout(600);
    await expect(trailNames(page)).toHaveText(["E2"]);
  });

  test("a ninth distinct note keeps the last eight", async ({ page }) => {
    await start(page);
    await expect(trailNames(page)).toHaveText(["E2"], { timeout: 4000 });
    for (let midi = 41; midi <= 48; midi++) await playNote(page, midiHz(midi));
    await expect(trailNames(page)).toHaveCount(8);
    await expect(trailNames(page)).toHaveText(["F2", "F♯2", "G2", "G♯2", "A2", "A♯2", "B2", "C3"]);
  });

  test("stays after silence and clears after Stop", async ({ page }) => {
    await start(page);
    await expect(trailNames(page)).toHaveText(["E2"], { timeout: 4000 });
    await playNote(page, 110);
    await silenceMic(page);
    await expect(page.locator("#note-reader")).toHaveAttribute("data-has-reading", "false", { timeout: 4000 });
    await expect(trailNames(page)).toHaveText(["E2", "A2"]);
    await page.locator("#note-reader-stop").click();
    await expect(page.locator("#note-reader")).toHaveAttribute("data-phase", "start");
    await expect(trailNames(page)).toHaveCount(0);
  });

  test("clears after a block change", async ({ page }) => {
    await start(page);
    await expect(trailNames(page)).toHaveText(["E2"], { timeout: 4000 });
    await practiceItems(page).nth(1).click();
    await expect(page.locator("#note-reader")).toHaveAttribute("data-phase", "start");
    await expect(trailNames(page)).toHaveCount(0);
  });

  test("announces a stable note once, with the solfege line", async ({ page }) => {
    await start(page);
    const announce = page.locator("#note-reader-announce");
    await expect(announce).toHaveText("E2, Mi 2", { timeout: 4000 });
    await playNote(page, 110);
    await expect(announce).toHaveText("A2, Lá 2");
    await silenceMic(page);
    await page.waitForTimeout(1500);
    await expect(announce).toHaveText("A2, Lá 2");
    await page.locator("#note-reader-stop").click();
    await expect(announce).toHaveText("");
  });
});

test.describe("US2 trail en-US", () => {
  test.use({ locale: "en-US" });

  test("names the entries in English with no solfege in the announcement", async ({ page }) => {
    await setUp(page);
    await start(page);
    await expect(page.locator("ol#note-reader-trail")).toHaveAttribute("aria-label", "Notes just played");
    await expect(trailNames(page)).toHaveText(["E2"], { timeout: 4000 });
    await expect(page.locator("#note-reader-announce")).toHaveText("E2");
  });
});

// US4: problems with the microphone or the sound. The rest of the session keeps working.

test.describe("US4 failures", () => {
  test.use({ locale: "en-US" });

  const CAUSES: Array<[string, string, string]> = [
    ["NotAllowedError", "denied", "No microphone access."],
    ["NotFoundError", "missing", "No microphone found."],
    ["NotReadableError", "in_use", "The microphone is in use."],
  ];

  for (const [name, cause, title] of CAUSES) {
    test(`${name} shows its own message and Try again while the timer and metronome keep working`, async ({ page }) => {
      await setUp(page, [{ day: 2, count: 1, duration_minutes: 5, tools: ["metronome", "note_reader"], start_bpm: 60, target_bpm: 80 }], {
        mic: { reject: name },
      });
      await page.locator("#note-reader-start").click();
      await expect(page.locator("#note-reader")).toHaveAttribute("data-phase", "error");
      await expect(page.locator("#note-reader-error")).toHaveAttribute("role", "alert");
      await expect(page.locator("#note-reader-error")).toHaveAttribute("data-cause", cause);
      await expect(page.locator("#note-reader-error .notice-title")).toHaveText(title);
      await expect(page.locator("#note-reader-retry")).toBeFocused();
      await expect(page.locator("#note-reader-retry")).toHaveText("Try again");
      await expect(page.locator("#note-reader-note")).toHaveCount(0);
      await expect(page.locator("#practice-timer")).toBeVisible();
      await page.locator("#metronome-toggle").click();
      await expect(page.locator("#practice-engine")).toHaveAttribute("data-metronome", "on");
      await page.locator("#note-reader-retry").click();
      await expect(page.locator("#note-reader-error")).toBeVisible();
      expect(await microphoneCalls(page)).toBe(2);
    });
  }

  test("an unsupported browser shows the unsupported message and Try again", async ({ page }) => {
    await page.addInitScript(() => {
      (window as unknown as { AudioWorkletNode?: unknown }).AudioWorkletNode = undefined;
    });
    await setUp(page);
    await page.locator("#note-reader-start").click();
    await expect(page.locator("#note-reader-error")).toHaveAttribute("data-cause", "unsupported");
    await expect(page.locator("#note-reader-retry")).toBeFocused();
    await expect(page.locator("#practice-timer")).toBeVisible();
    expect(await microphoneCalls(page)).toBe(0);
  });

  test("noise and unpitched sound show no note and add nothing to the trail", async ({ page }) => {
    await setUp(page, undefined, { mic: { frequency: 65 } });
    await start(page);
    await page.waitForTimeout(800);
    await expect(page.locator("#note-reader-note")).toHaveText("—");
    await expect(page.locator("#note-reader")).toHaveAttribute("data-has-reading", "false");
    await expect(trailNames(page)).toHaveCount(0);
    await setMicFrequency(page, 1450);
    await page.waitForTimeout(800);
    await expect(page.locator("#note-reader-note")).toHaveText("—");
    await expect(trailNames(page)).toHaveCount(0);
  });

  test("a disconnection shows the message in the start state and does not restart", async ({ page }) => {
    await setUp(page);
    await start(page);
    await disconnectMic(page);
    await expect(page.locator("#note-reader")).toHaveAttribute("data-phase", "start");
    await expect(page.locator("#note-reader-disconnected")).toBeVisible();
    await expect(page.locator("#note-reader-start")).toBeVisible();
    await page.waitForTimeout(500);
    expect(await microphoneCalls(page)).toBe(1);
    await page.locator("#note-reader-start").click();
    await expect(page.locator("#note-reader")).toHaveAttribute("data-phase", "listening");
    await expect(page.locator("#note-reader-disconnected")).toHaveCount(0);
  });
});

test.describe("US4 ambient sound", () => {
  test("the notice shows while the metronome runs during listening and goes away after, without stopping it", async ({ page }) => {
    await setUp(page, [{ day: 2, count: 1, duration_minutes: 5, tools: ["metronome", "note_reader"], start_bpm: 60, target_bpm: 80 }]);
    await start(page);
    await expect(page.locator("#note-reader-ambient")).toHaveCount(0);
    await page.locator("#metronome-toggle").click();
    await expect(page.locator("#note-reader-ambient")).toBeVisible();
    await expect(page.locator("#practice-engine")).toHaveAttribute("data-metronome", "on");
    await expect(page.locator("#note-reader")).toHaveAttribute("data-phase", "listening");
    await page.locator("#metronome-toggle").click();
    await expect(page.locator("#note-reader-ambient")).toHaveCount(0);
  });

  test("the notice shows while a clip plays and goes away when it stops, without stopping the clip", async ({ page }) => {
    await installFakePlayer(page);
    const clips = [{ video_id: "dQw4w9WgXcQ", start: 135, end: 165, name: "Solo intro", loop: false }];
    await setUp(page, [{ day: 2, count: 1, duration_minutes: 10, tools: ["note_reader"], clips }]);
    await expect(page.locator("#practice-player")).toHaveAttribute("data-status", "ready");
    await start(page);
    await expect(page.locator("#note-reader-ambient")).toHaveCount(0);
    await page.locator("#practice-player-play").click();
    await expect(page.locator("#practice-player")).toHaveAttribute("data-status", "playing");
    await expect(page.locator("#note-reader-ambient")).toBeVisible();
    await expect(page.locator("#note-reader")).toHaveAttribute("data-phase", "listening");
    await page.locator("#practice-player-play").click();
    await expect(page.locator("#practice-player")).toHaveAttribute("data-status", "paused");
    await expect(page.locator("#note-reader-ambient")).toHaveCount(0);
  });
});

// US5: one microphone tool listens at a time; a displaced tool stops without an error.

test.describe("US5 one microphone tool at a time", () => {
  test.use({ locale: "pt-BR" });

  const phases = (page: Page) =>
    Promise.all([
      page.locator("#tuner").getAttribute("data-phase"),
      page.locator("#recorder").getAttribute("data-phase"),
      page.locator("#note-reader").getAttribute("data-phase"),
    ]);

  /** Exactly one tool holds the microphone and none shows an error. */
  async function expectOnly(page: Page, tool: "tuner" | "recorder" | "note-reader") {
    const active = { tuner: "listening", recorder: "recording", "note-reader": "listening" } as const;
    await expect(page.locator(`#${tool}`)).toHaveAttribute("data-phase", active[tool]);
    const [tuner, rec, reader] = await phases(page);
    const holding = [tuner === "listening", rec === "recording", reader === "listening"].filter(Boolean);
    expect(holding).toHaveLength(1);
    await expect(page.locator("#tuner-error, #recorder-error, #note-reader-error")).toHaveCount(0);
  }

  test("tuner → Note Reader → recorder → Note Reader, each time with exactly one tool listening", async ({ page }) => {
    await setUp(page, [{ day: 2, count: 1, duration_minutes: 5, tools: ["tuner", "recorder", "note_reader"] }]);
    await page.clock.resume();

    await page.locator("#tuner-start").click();
    await expectOnly(page, "tuner");

    await page.locator("#note-reader-start").click();
    await expectOnly(page, "note-reader");
    await expect(page.locator("#tuner")).toHaveAttribute("data-phase", "start");
    await expect(page.locator("#note-reader-stop")).toBeFocused();

    await page.locator("#recorder-start").click();
    await expectOnly(page, "recorder");
    await expect(page.locator("#note-reader")).toHaveAttribute("data-phase", "start");
    await expect(trailNames(page)).toHaveCount(0);
    await page.waitForTimeout(800);

    // Note Reader displaces the recording, which moves to review as if "Stop" was pressed.
    await page.locator("#note-reader-start").click();
    await expect(page.locator("#note-reader")).toHaveAttribute("data-phase", "listening");
    await expect(page.locator("#recorder")).toHaveAttribute("data-phase", "review");
    await expect(page.locator("#recorder-review")).toBeVisible();
    await expect(page.locator("#recorder-keep")).toBeVisible();
    await expect(page.locator("#tuner-error, #recorder-error, #note-reader-error")).toHaveCount(0);
    await expect(page.locator("#note-reader-stop")).toBeFocused();

    // The displaced take can still be kept.
    await page.locator("#recorder-keep").click();
    await expect(page.locator("#recorder")).toHaveAttribute("data-phase", "ready");
  });

  test("starting the tuner stops Note Reader and empties its trail", async ({ page }) => {
    await setUp(page, [{ day: 2, count: 1, duration_minutes: 5, tools: ["tuner", "recorder", "note_reader"] }]);
    await start(page);
    await playNote(page, midiHz(45));
    await expect(trailNames(page)).toHaveCount(1);

    await page.locator("#tuner-start").click();
    await expectOnly(page, "tuner");
    await expect(page.locator("#note-reader")).toHaveAttribute("data-phase", "start");
    await expect(trailNames(page)).toHaveCount(0);
  });
});
