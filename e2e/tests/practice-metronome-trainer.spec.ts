import { test as base, expect } from "@playwright/test";
import { installFakePlayer } from "../support/clip_player";
import { metronomeProbe, openPractice, seedPlan, signInFresh } from "../support/practice";

// 052 US1: the speed trainer climbs from a start tempo to a target on bar downbeats and holds there.
// The block's 60→80 range is typed over with a fast range (200→240) so the whole climb fits in
// seconds; the arithmetic of the 60→80 table is covered in Vitest.

// `withClip` seeds a clip and the fake player for the mute cases (US5); every other case runs without them.
const test = base.extend<{ withClip: boolean }>({ withClip: [false, { option: true }] });

test.use({ timezoneId: "UTC" });

const FIELDS = { start: "200", target: "240", increment: "10", bars: "2" };

test.beforeEach(async ({ page, withClip }) => {
  await signInFresh(page);
  if (withClip) await installFakePlayer(page);
  const weekday = ((new Date().getUTCDay() + 6) % 7) + 1;
  const clips = withClip ? [{ video_id: "dQw4w9WgXcQ", start: 135, end: 165, name: "Solo intro", loop: false }] : undefined;
  await seedPlan(page, [{ day: weekday, count: 1, duration_minutes: 5, tools: ["metronome"], start_bpm: 60, target_bpm: 80, clips }]);
  await openPractice(page);
  if (withClip) await expect(page.locator("#practice-player")).toHaveAttribute("data-status", "ready");
});

async function chooseTrainer(page: import("@playwright/test").Page) {
  await page.locator("#metronome-mode-trainer").check();
  await expect(page.locator("#practice-engine")).toHaveAttribute("data-metronome-mode", "trainer");
  await expect(page.locator("#metronome-trainer")).toBeVisible();
}

async function fill(page: import("@playwright/test").Page, fields: Record<string, string>) {
  for (const [field, value] of Object.entries(fields)) await page.locator(`#metronome-trainer-${field}`).fill(value);
}

test("opens in Fixed with the form hidden, and Speed trainer prefills the block's range", async ({ page }) => {
  await expect(page.locator("#metronome-mode-fixed")).toBeChecked();
  await expect(page.locator("#practice-engine")).toHaveAttribute("data-metronome-mode", "fixed");
  await expect(page.locator("#metronome-trainer")).toBeHidden();

  await chooseTrainer(page);
  await expect(page.locator("#metronome-trainer-start")).toHaveValue("60");
  await expect(page.locator("#metronome-trainer-target")).toHaveValue("80");
  await expect(page.locator("#metronome-trainer-increment")).toHaveValue("5");
  await expect(page.locator("#metronome-trainer-bars")).toHaveValue("4");
});

test("climbs two bars per step from the start tempo and holds at the target (SC-001)", async ({ page }) => {
  await chooseTrainer(page);
  await fill(page, FIELDS);
  await page.locator("#metronome-toggle").click();
  await expect(page.locator("#practice-engine")).toHaveAttribute("data-metronome", "on");
  await expect(page.locator("#metronome-bpm")).toHaveAttribute("data-bpm", "200");

  // Five steps of two 4/4 bars (200, 210, 220, 230, 240), then the target keeps playing.
  await expect(page.locator("#metronome-bpm")).toHaveAttribute("data-bpm", "240", { timeout: 20_000 });
  await expect.poll(async () => (await metronomeProbe(page)).clicks.length, { timeout: 20_000 }).toBeGreaterThanOrEqual(48);

  const clicks = [...(await metronomeProbe(page)).clicks].sort((a, b) => a - b);
  const tempos = [200, 210, 220, 230, 240];
  tempos.forEach((bpm, step) => {
    for (let i = step * 8; i < step * 8 + 8; i++) {
      const interval = clicks[i + 1] - clicks[i];
      expect(Math.abs(interval - 60000 / bpm), `step ${step} click ${i}`).toBeLessThanOrEqual(5);
    }
  });
  for (let i = 40; i < 47; i++) expect(Math.abs(clicks[i + 1] - clicks[i] - 60000 / 240)).toBeLessThanOrEqual(5);
  await expect(page.locator("#practice-engine")).toHaveAttribute("data-metronome", "on");
});

test("a new start after a stop begins again at the start tempo (US1-5)", async ({ page }) => {
  await chooseTrainer(page);
  await fill(page, FIELDS);
  await page.locator("#metronome-toggle").click();
  await expect(page.locator("#metronome-bpm")).toHaveAttribute("data-bpm", "210", { timeout: 10_000 });

  await page.locator("#metronome-toggle").click();
  await expect(page.locator("#practice-engine")).toHaveAttribute("data-metronome", "off");
  await page.locator("#metronome-toggle").click();
  await expect(page.locator("#practice-engine")).toHaveAttribute("data-metronome", "on");
  await expect(page.locator("#metronome-bpm")).toHaveAttribute("data-bpm", "200");
});

// 052 US2: the progress line shows where the run is, and #practice-status says it once per change.

test("shows the climb in the progress line and announces each tempo change once (SC-006)", async ({ page }) => {
  await chooseTrainer(page);
  await fill(page, FIELDS);
  const status = page.locator("#practice-status");
  const progress = page.locator("#metronome-trainer-progress");
  await expect(progress).toBeHidden();

  // Record every distinct status text so a repeated or missing announcement shows up.
  await page.evaluate(() => {
    const region = document.getElementById("practice-status")!;
    const seen: string[] = [];
    (window as unknown as { __statusSeen: string[] }).__statusSeen = seen;
    new MutationObserver(() => {
      const text = region.textContent ?? "";
      if (text && seen.at(-1) !== text) seen.push(text);
    }).observe(region, { childList: true, characterData: true, subtree: true });
  });

  await page.locator("#metronome-toggle").click();
  await expect(progress).toHaveText("200→240 bpm · Etapa 1 de 5");
  await expect(status).toContainText("Treino de velocidade: 200→240 bpm, 5 etapas");
  await expect(page.locator("#practice-engine")).toHaveAttribute("data-trainer", "climbing");
  await expect(page.locator("#practice-engine")).toHaveAttribute("data-trainer-step", "1");

  await expect(progress).toHaveText("210→240 bpm · Etapa 2 de 5", { timeout: 10_000 });
  await expect(status).toHaveText("210 bpm · etapa 2 de 5");

  // Holding: the last step shows the reached text and announces the target once.
  await expect(progress).toHaveText("Alvo alcançado · mantendo", { timeout: 20_000 });
  await expect(page.locator("#practice-engine")).toHaveAttribute("data-trainer", "holding");
  await expect(status).toHaveText("Alvo alcançado: 240 bpm");

  const seen = await page.evaluate(() => (window as unknown as { __statusSeen: string[] }).__statusSeen);
  expect(seen).toHaveLength(1 + 4);
  expect(seen.filter((text) => text.startsWith("Alvo alcançado"))).toHaveLength(1);

  // Stopping clears the line.
  await page.locator("#metronome-toggle").click();
  await expect(progress).toBeHidden();
  await expect(page.locator("#practice-engine")).toHaveAttribute("data-trainer", "idle");
});

test("relabels the progress line when the language changes to English, keeping the run", async ({ page }) => {
  await chooseTrainer(page);
  await fill(page, FIELDS);
  await page.locator("#metronome-toggle").click();
  await expect(page.locator("#metronome-trainer-progress")).toHaveText("200→240 bpm · Etapa 1 de 5");

  await page.evaluate(() => {
    document.documentElement.lang = "en-US";
    window.dispatchEvent(new CustomEvent("fm:language-changed"));
  });
  await expect(page.locator("#metronome-trainer-progress")).toHaveText("200→240 bpm · Step 1 of 5");
  await expect(page.locator("#metronome-trainer-summary")).toHaveText("+10 bpm every 2 bars");
  await expect(page.locator("#practice-engine")).toHaveAttribute("data-metronome", "on");
});

// 052 US3: at the target the run either holds there or stops after the target step.

test("Hold at target is the default and keeps playing at the target", async ({ page }) => {
  await chooseTrainer(page);
  await expect(page.locator("#metronome-trainer-hold")).toBeChecked();
  await fill(page, { ...FIELDS, bars: "1" });
  await page.locator("#metronome-toggle").click();
  await expect(page.locator("#practice-engine")).toHaveAttribute("data-trainer", "holding", { timeout: 20_000 });
  await expect(page.locator("#metronome-bpm")).toHaveAttribute("data-bpm", "240");
  // Several more bars of the target (1 s each at 240 bpm): still playing.
  await page.waitForTimeout(3_000);
  await expect(page.locator("#practice-engine")).toHaveAttribute("data-metronome", "on");
  await expect(page.locator("#practice-engine")).toHaveAttribute("data-trainer", "holding");
});

test("Stop at target plays the target step, then stops with the target tempo shown", async ({ page }) => {
  await chooseTrainer(page);
  await fill(page, { ...FIELDS, bars: "1" });
  await page.locator("#metronome-trainer-stop").check();
  await expect(page.locator("#metronome-trainer-stop")).toBeChecked();
  await page.locator("#metronome-toggle").click();
  await expect(page.locator("#practice-engine")).toHaveAttribute("data-metronome", "on");

  await expect(page.locator("#practice-engine")).toHaveAttribute("data-metronome", "off", { timeout: 20_000 });
  await expect(page.locator("#metronome-bpm")).toHaveAttribute("data-bpm", "240");
  await expect(page.locator("#practice-engine")).toHaveAttribute("data-trainer", "idle");
  await expect(page.locator("#practice-engine")).toHaveAttribute("data-metronome-mode", "trainer");
  await expect(page.locator("#practice-status")).toHaveText("Treino de velocidade concluído em 240 bpm");

  // The form keeps its settings; a new start begins again at the start tempo.
  await page.locator("#metronome-toggle").click();
  await expect(page.locator("#practice-engine")).toHaveAttribute("data-metronome", "on");
  await expect(page.locator("#metronome-bpm")).toHaveAttribute("data-bpm", "200");
});

// 052 US4: invalid settings are refused with per-field errors; any manual intervention ends the run.

test("refuses a target below the start and a BPM of 300 with errors, no sound and focus on the field", async ({ page }) => {
  await chooseTrainer(page);
  await fill(page, { start: "60", target: "50" });
  await page.locator("#metronome-toggle").click();

  await expect(page.locator("#practice-engine")).toHaveAttribute("data-metronome", "off");
  await expect(page.locator("#metronome-trainer-target-error")).toContainText("O alvo deve ser maior");
  await expect(page.locator("#metronome-trainer-target")).toHaveAttribute("aria-invalid", "true");
  await expect(page.locator("#metronome-trainer-target")).toHaveAttribute("aria-describedby", "metronome-trainer-target-error");
  await expect(page.locator("#metronome-trainer-target")).toBeFocused();
  await expect(page.locator("#practice-alert")).toHaveText("O treino de velocidade não começou. Corrija os campos destacados.");
  await expect(page.locator("#metronome-trainer-target")).toHaveValue("50");
  expect((await metronomeProbe(page)).clicks).toHaveLength(0);

  // The error goes away on the next valid input; a BPM of 300 is refused in turn.
  await page.locator("#metronome-trainer-target").fill("80");
  await expect(page.locator("#metronome-trainer-target-error")).toHaveCount(0);
  await page.locator("#metronome-trainer-start").fill("300");
  await page.locator("#metronome-toggle").click();
  await expect(page.locator("#metronome-trainer-start-error")).toContainText("40 a 240");
  await expect(page.locator("#metronome-trainer-start")).toBeFocused();
  await expect(page.locator("#practice-engine")).toHaveAttribute("data-metronome", "off");
});

test("a tempo step mid-run ends the trainer and the metronome keeps the chosen tempo (SC-005)", async ({ page }) => {
  await chooseTrainer(page);
  await fill(page, FIELDS);
  await page.locator("#metronome-toggle").click();
  await expect(page.locator("#practice-engine")).toHaveAttribute("data-trainer", "climbing");

  await page.locator("#metronome-step-p1").click();
  await expect(page.locator("#practice-engine")).toHaveAttribute("data-trainer", "idle");
  await expect(page.locator("#practice-engine")).toHaveAttribute("data-metronome", "on");
  const chosen = await page.locator("#metronome-bpm").getAttribute("data-bpm");
  expect(Number(chosen)).toBeGreaterThanOrEqual(201);
  await expect(page.locator("#metronome-trainer-progress")).toBeHidden();

  // The climb is over: after several bars the tempo is still the chosen one.
  await page.waitForTimeout(5_000);
  await expect(page.locator("#metronome-bpm")).toHaveAttribute("data-bpm", chosen!);
  await expect(page.locator("#practice-engine")).toHaveAttribute("data-metronome", "on");
});

test("tap tempo mid-run ends the trainer at the tapped tempo", async ({ page }) => {
  await chooseTrainer(page);
  await fill(page, FIELDS);
  await page.locator("#metronome-toggle").click();
  await expect(page.locator("#practice-engine")).toHaveAttribute("data-trainer", "climbing");

  await page.locator("#metronome-tap").click();
  await page.waitForTimeout(500);
  await page.locator("#metronome-tap").click();
  await expect(page.locator("#practice-engine")).toHaveAttribute("data-trainer", "idle");
  await expect(page.locator("#practice-engine")).toHaveAttribute("data-metronome", "on");
  const tapped = Number(await page.locator("#metronome-bpm").getAttribute("data-bpm"));
  expect(tapped).toBeGreaterThan(60);
  expect(tapped).toBeLessThan(180);
});

test("switching to Fixed mid-run keeps playing at the current tempo", async ({ page }) => {
  await chooseTrainer(page);
  await fill(page, FIELDS);
  await page.locator("#metronome-toggle").click();
  await expect(page.locator("#metronome-bpm")).toHaveAttribute("data-bpm", "210", { timeout: 10_000 });

  await page.locator("#metronome-mode-fixed").check();
  await expect(page.locator("#practice-engine")).toHaveAttribute("data-metronome-mode", "fixed");
  await expect(page.locator("#practice-engine")).toHaveAttribute("data-trainer", "idle");
  await expect(page.locator("#metronome-trainer")).toBeHidden();
  await expect(page.locator("#practice-engine")).toHaveAttribute("data-metronome", "on");
  const kept = await page.locator("#metronome-bpm").getAttribute("data-bpm");
  await page.waitForTimeout(4_000);
  await expect(page.locator("#metronome-bpm")).toHaveAttribute("data-bpm", kept!);
  await expect(page.locator("#practice-engine")).toHaveAttribute("data-metronome", "on");
});

// 052 US5: mute and the blocked-sound state work as for the fixed metronome; the climb goes on.

test.describe("muted by a playing clip", () => {
  test.use({ withClip: true });

  test("the display climbs on schedule while the metronome is silent", async ({ page }) => {
    const engine = page.locator("#practice-engine");
    await page.locator("#metronome-mute-video").click();
    await expect(page.locator("#metronome-mute-video")).toHaveAttribute("aria-pressed", "true");
    await chooseTrainer(page);
    await fill(page, FIELDS);
    await page.locator("#metronome-toggle").click();
    await expect(engine).toHaveAttribute("data-metronome-sound", "running");

    await page.locator("#practice-player-play").click();
    await expect(engine).toHaveAttribute("data-metronome-muted", "true", { timeout: 1000 });
    await expect(engine).toHaveAttribute("data-metronome", "on");

    // Steps keep coming at the bar boundaries (2 bars of 4/4 at 200 bpm = 2.4 s) and the target is announced.
    await expect(page.locator("#metronome-bpm")).toHaveAttribute("data-bpm", "210", { timeout: 10_000 });
    await expect(page.locator("#metronome-trainer-progress")).toHaveText("210→240 bpm · Etapa 2 de 5");
    await expect(engine).toHaveAttribute("data-trainer", "holding", { timeout: 20_000 });
    await expect(page.locator("#metronome-bpm")).toHaveAttribute("data-bpm", "240");
    await expect(page.locator("#practice-status")).toHaveText("Alvo alcançado: 240 bpm");
    await expect(engine).toHaveAttribute("data-metronome-muted", "true");
  });
});

test("blocked sound shows the blocked state while the climb continues on the visual clock", async ({ page }) => {
  await page.addInitScript(() => {
    class LockedContext {
      state = "suspended";
      currentTime = 0;
      destination = {};
      resume() {
        return new Promise<void>(() => undefined);
      }
      addEventListener() {}
      removeEventListener() {}
      createGain() {
        return { gain: { setValueAtTime() {}, linearRampToValueAtTime() {} }, connect() {}, disconnect() {} };
      }
      createOscillator() {
        return { frequency: { value: 0 }, connect() {}, disconnect() {}, start() {}, stop() {} };
      }
    }
    (window as unknown as { AudioContext: unknown }).AudioContext = LockedContext;
  });
  await page.reload();
  const engine = page.locator("#practice-engine");
  await expect(engine).toHaveAttribute("data-view", "session");
  await chooseTrainer(page);
  await fill(page, FIELDS);
  await page.locator("#metronome-toggle").click();

  await expect(engine).toHaveAttribute("data-metronome-sound", "blocked", { timeout: 5_000 });
  await expect(page.locator("#metronome-sound-message")).not.toBeEmpty();
  await expect(engine).toHaveAttribute("data-metronome", "on");

  await expect(page.locator("#metronome-bpm")).toHaveAttribute("data-bpm", "210", { timeout: 10_000 });
  await expect(engine).toHaveAttribute("data-trainer", "holding", { timeout: 20_000 });
  await expect(page.locator("#metronome-bpm")).toHaveAttribute("data-bpm", "240");
  await expect(engine).toHaveAttribute("data-metronome-sound", "blocked");
});
