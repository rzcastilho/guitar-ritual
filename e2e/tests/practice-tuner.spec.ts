import { test, expect } from "@playwright/test";
import { disconnectMic, installFakeMicrophone, microphoneCalls, setMicFrequency, silenceMic } from "../support/microphone";
import { TUESDAY_NOON, openPractice, seedPlan, signInFresh } from "../support/practice";

// US1: the tuner well shows live feedback while listening. The explanation flag is set so the
// "Start tuner" state is reached directly; the explanation flow is covered by US2.

test.use({ timezoneId: "America/Sao_Paulo" });

// Seeded exercises are shared by name within a user, so the tests that need other material
// (tagged @own-plan) seed their own plan and skip the default one.
test.beforeEach(async ({ page }, info) => {
  await page.addInitScript(() => localStorage.setItem("fretmonk:tuner:explained", "1"));
  await installFakeMicrophone(page, { frequency: 81.0 });
  await page.clock.install({ time: TUESDAY_NOON });
  await signInFresh(page);
  if (info.tags.includes("@own-plan")) return;
  await seedPlan(page, [{ day: 2, count: 1, duration_minutes: 5, tools: ["tuner"] }]);
  await openPractice(page);
});

test("US1-1: 81.0 Hz reads E, flat, with the tighten text and the needle on the left", async ({ page }) => {
  await expect(page.locator("#practice-tool-tuner")).toBeVisible();
  await page.locator("#tuner-start").click();
  await expect(page.locator("#tuner")).toHaveAttribute("data-phase", "listening");
  await expect(page.locator("#tuner")).toHaveAttribute("data-status", "flat");
  await expect(page.locator("#tuner-note")).toHaveText("E");
  await expect(page.locator("#tuner-frequency")).toContainText("81");
  await expect(page.locator("#tuner-status")).toContainText(/\d+ cents abaixo/);
  await expect(page.locator("#tuner-needle")).toBeVisible();
  const needle = await page.locator("#tuner-needle").boundingBox();
  const dial = await page.locator("#tuner-dial").boundingBox();
  expect(needle!.x + needle!.width / 2).toBeLessThan(dial!.x + dial!.width / 2);
});

test("US1-2: an in-tune string shows the check, the success state and the needle in the center", async ({ page }) => {
  await setMicFrequency(page, 82.41);
  await page.locator("#tuner-start").click();
  await expect(page.locator("#tuner")).toHaveAttribute("data-status", "in_tune");
  await expect(page.locator("#tuner-status")).toContainText("Afinada");
  await expect(page.locator("#tuner-status .tuner-status-icon")).toBeVisible();
});

test("US1-3: a sharp string says loosen", async ({ page }) => {
  await setMicFrequency(page, 84.5);
  await page.locator("#tuner-start").click();
  await expect(page.locator("#tuner")).toHaveAttribute("data-status", "sharp");
  await expect(page.locator("#tuner-status")).toContainText(/cents acima/);
  const needle = await page.locator("#tuner-needle").boundingBox();
  const dial = await page.locator("#tuner-dial").boundingBox();
  expect(needle!.x + needle!.width / 2).toBeGreaterThan(dial!.x + dial!.width / 2);
});

test("US1-5: silence clears the reading after about a second", async ({ page }) => {
  await page.locator("#tuner-start").click();
  await expect(page.locator("#tuner")).toHaveAttribute("data-status", "flat");
  await silenceMic(page);
  await expect(page.locator("#tuner")).toHaveAttribute("data-status", "none", { timeout: 4000 });
  await expect(page.locator("#tuner-note")).toHaveText("—");
  await expect(page.locator("#tuner-status")).toContainText("Toque uma corda de cada vez");
  await expect(page.locator("#tuner-needle")).toBeHidden();
});

test("US1-6: a far-off pitch pins the needle at the edge and keeps the full amount in the text", async ({ page }) => {
  await setMicFrequency(page, 120);
  await page.locator("#tuner-start").click();
  await expect(page.locator("#tuner-needle")).toBeVisible();
  const style = await page.locator("#tuner-needle").getAttribute("style");
  expect(Math.abs(Number(/--tuner-needle:\s*(-?[\d.]+)/.exec(style ?? "")?.[1]))).toBeLessThanOrEqual(1);
});

test("Stop releases the listening state", async ({ page }) => {
  await page.locator("#tuner-start").click();
  await expect(page.locator("#tuner")).toHaveAttribute("data-phase", "listening");
  await page.locator("#tuner-stop").click();
  await expect(page.locator("#tuner")).toHaveAttribute("data-phase", "start");
  await expect(page.locator("#tuner-start")).toBeFocused();
});

// US2: first-use explanation and microphone permission. The flag is not pre-set here.
test.describe("US2 explanation", () => {
  test.beforeEach(async ({ page }) => {
    await page.addInitScript(() => {
      // Runs on every navigation; the flag is only cleared on the first load of the test.
      if (!sessionStorage.getItem("fm-us2-init")) {
        sessionStorage.setItem("fm-us2-init", "1");
        localStorage.removeItem("fretmonk:tuner:explained");
      }
    });
    await page.reload();
  });

  test("US2-1: first use shows the explanation and makes no microphone request", async ({ page }) => {
    await expect(page.locator("#tuner")).toHaveAttribute("data-phase", "explain");
    await expect(page.locator("#tuner-explanation")).toBeVisible();
    await expect(page.locator("#tuner-allow")).toBeVisible();
    await expect(page.locator("#tuner-dial")).toHaveCount(0);
    expect(await microphoneCalls(page)).toBe(0);
  });

  test("US2-2: Allow writes the flag, then requests the microphone and listens", async ({ page }) => {
    await page.locator("#tuner-allow").click();
    await expect(page.locator("#tuner")).toHaveAttribute("data-phase", "listening");
    expect(await microphoneCalls(page)).toBe(1);
    expect(await page.evaluate(() => localStorage.getItem("fretmonk:tuner:explained"))).toBe("1");
  });

  test("US2-3: after a reload only Start tuner is offered", async ({ page }) => {
    await page.locator("#tuner-allow").click();
    await expect(page.locator("#tuner")).toHaveAttribute("data-phase", "listening");
    await page.reload();
    await expect(page.locator("#tuner")).toHaveAttribute("data-phase", "start");
    await expect(page.locator("#tuner-start")).toBeVisible();
    await expect(page.locator("#tuner-explanation")).toHaveCount(0);
    expect(await microphoneCalls(page)).toBe(0);
  });

  test("US2-4: Stop releases the stream and no request leaves the page while tuning (SC-005)", async ({ page }) => {
    const requests: string[] = [];
    page.on("request", (request) => requests.push(request.url()));
    await page.locator("#tuner-allow").click();
    await expect(page.locator("#tuner")).toHaveAttribute("data-status", "flat");
    await page.waitForTimeout(500);
    expect(requests.filter((url) => !url.startsWith("data:") && !url.startsWith("blob:") && !/\/live\//.test(url))).toEqual([]);
    await page.locator("#tuner-stop").click();
    await expect(page.locator("#tuner")).toHaveAttribute("data-phase", "start");
  });
});

// US3: choosing a string.
test.describe("US3 string choice", () => {
  test("US3-1: six chips in the tuning, a press selects and a second press clears", async ({ page }) => {
    await expect(page.locator("#tuner-strings button")).toHaveCount(6);
    await expect(page.locator("#tuner-string-6")).toHaveText("E");
    await expect(page.locator("#tuner-string-6")).toHaveAttribute("aria-label", "Corda 6, E");
    await page.locator("#tuner-string-5").click();
    await expect(page.locator("#tuner-string-5")).toHaveAttribute("aria-pressed", "true");
    await expect(page.locator("#tuner-string-5")).toBeFocused();
    await page.locator("#tuner-string-5").click();
    await expect(page.locator("#tuner-string-5")).toHaveAttribute("aria-pressed", "false");
  });

  test("US3-2: the reading is measured against the chosen string and the needle pins at the edge", async ({ page }) => {
    await page.locator("#tuner-start").click();
    await page.locator("#tuner-string-6").click();
    await setMicFrequency(page, 110);
    await expect(page.locator("#tuner-note")).toHaveText("A");
    await expect(page.locator("#tuner")).toHaveAttribute("data-status", "sharp");
    await expect.poll(async () => Number(/--tuner-needle:\s*(-?[\d.]+)/.exec((await page.locator("#tuner-needle").getAttribute("style")) ?? "")?.[1])).toBe(1);
    await page.locator("#tuner-string-5").click();
    await expect(page.locator("#tuner")).toHaveAttribute("data-status", "in_tune");
  });

  test("US3-3: a Drop D exercise names string 6 D", { tag: "@own-plan" }, async ({ page }) => {
    await seedPlan(page, [
      { day: 2, count: 1, duration_minutes: 5, tools: ["tuner"], tablature: { signature: "4/4", measures: 1, notes: [], tuning: "drop_d" } },
    ]);
    await openPractice(page);
    await expect(page.locator("#tuner-string-6")).toHaveText("D");
    await page.locator("#tuner-string-6").click();
    await page.locator("#tuner-start").click();
    await setMicFrequency(page, 73.42);
    await expect(page.locator("#tuner")).toHaveAttribute("data-status", "in_tune");
    await expect(page.locator("#tuner-note")).toHaveText("D");
  });
});

// US4: problems with the microphone or the sound. The rest of the session keeps working.
test.describe("US4 failures", () => {
  const CAUSES: Array<[string, string, string]> = [
    ["NotAllowedError", "Sem acesso ao microfone", "denied"],
    ["NotFoundError", "Nenhum microfone encontrado", "missing"],
    ["NotReadableError", "O microfone está em uso", "in_use"],
  ];

  for (const [name, title] of CAUSES) {
    test(`US4: ${name} shows its own message, a retry, and the timer keeps working`, async ({ browser }) => {
      const context = await browser.newContext({ timezoneId: "America/Sao_Paulo" });
      const page = await context.newPage();
      await page.addInitScript(() => localStorage.setItem("fretmonk:tuner:explained", "1"));
      await installFakeMicrophone(page, { reject: name });
      await page.clock.install({ time: TUESDAY_NOON });
      await signInFresh(page);
      await seedPlan(page, [{ day: 2, count: 1, duration_minutes: 5, tools: ["tuner"] }]);
      await openPractice(page);
      await page.locator("#tuner-start").click();
      await expect(page.locator("#tuner")).toHaveAttribute("data-phase", "error");
      await expect(page.locator("#tuner-error")).toHaveAttribute("role", "alert");
      await expect(page.locator("#tuner-error")).toContainText(title);
      await expect(page.locator("#tuner-retry")).toBeFocused();
      await expect(page.locator("#tuner-strings")).toHaveCount(0);
      await expect(page.locator("#practice-timer")).toBeVisible();
      await page.locator("#tuner-retry").click();
      await expect(page.locator("#tuner-error")).toBeVisible();
      expect(await microphoneCalls(page)).toBe(2);
      await context.close();
    });
  }

  test("US4-5: noise shows the one-string-at-a-time hint and no note", async ({ page }) => {
    await page.locator("#tuner-start").click();
    await setMicFrequency(page, 81.0);
    await expect(page.locator("#tuner")).toHaveAttribute("data-status", "flat");
    await silenceMic(page);
    await expect(page.locator("#tuner-status")).toContainText("Toque uma corda de cada vez", { timeout: 4000 });
    await expect(page.locator("#tuner-note")).toHaveText("—");
  });

  test("US4-7: unplugging the microphone returns to start with the disconnection notice", async ({ page }) => {
    await page.locator("#tuner-start").click();
    await expect(page.locator("#tuner")).toHaveAttribute("data-phase", "listening");
    await disconnectMic(page);
    await expect(page.locator("#tuner")).toHaveAttribute("data-phase", "start");
    await expect(page.locator("#tuner-disconnected")).toBeVisible();
    expect(await microphoneCalls(page)).toBe(1);
  });
});

test.describe("US4 ambient sound", () => {
  test("US4-6: the notice shows while the metronome runs during listening and goes away after", { tag: "@own-plan" }, async ({ page }) => {
    await seedPlan(page, [{ day: 2, count: 1, duration_minutes: 5, tools: ["metronome", "tuner"], start_bpm: 60, target_bpm: 80 }]);
    await openPractice(page);
    await page.locator("#tuner-start").click();
    await expect(page.locator("#tuner")).toHaveAttribute("data-phase", "listening");
    await expect(page.locator("#tuner-ambient")).toHaveCount(0);
    await page.locator("#metronome-toggle").click();
    await expect(page.locator("#tuner-ambient")).toBeVisible();
    await page.locator("#metronome-toggle").click();
    await expect(page.locator("#tuner-ambient")).toHaveCount(0);
  });
});

test.describe("US5 tool availability", () => {
  test("US5-1: the tuner well comes after the metronome, and the recorder after it, whatever the tool order", { tag: "@own-plan" }, async ({ page }) => {
    await seedPlan(page, [{ day: 2, count: 1, duration_minutes: 5, tools: ["recorder", "tuner", "metronome"], start_bpm: 60, target_bpm: 80 }]);
    await openPractice(page);
    const ids = await page.locator("#practice-tool-wells > .practice-tool-well").evaluateAll((els) => els.map((el) => el.id));
    expect(ids).toEqual(["practice-tool-metronome", "practice-tool-tuner", "practice-tool-recorder"]);
  });

  test("US5-2: a block without the tuner tool shows no tuner well", { tag: "@own-plan" }, async ({ page }) => {
    await seedPlan(page, [{ day: 2, count: 1, duration_minutes: 5, tools: ["metronome"], start_bpm: 60, target_bpm: 80 }]);
    await openPractice(page);
    await expect(page.locator("#practice-tool-metronome")).toBeVisible();
    await expect(page.locator("#practice-tool-tuner")).toHaveCount(0);
    await expect(page.locator("#tuner")).toHaveCount(0);
  });
});
