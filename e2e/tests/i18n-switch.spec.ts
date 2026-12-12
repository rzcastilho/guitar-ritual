import { test, expect, type Page } from "@playwright/test";
import { signIn } from "../support/auth";
import { fillExercise, openNewExercise, signInFresh } from "../support/exercises";
import { TUESDAY, TUESDAY_NOON, openPractice, practiceItems, seedPlan, sessionsOn, timerSeconds } from "../support/practice";
import { cell, openNewWithStaff, selectCell, storedTablature } from "../support/tablature";

// 034 US2: the language is switched from the account menu without a reload, is stored on the
// account, and nothing in progress is lost.

let personaCount = 0;
const fresh = () => {
  const id = `${Date.now().toString(36)}-${process.pid}-${personaCount++}`;
  return { sub: `e2e-i18n-switch-${id}`, email: `i18n.switch.${id}@example.test`, name: "Switch Tester" };
};

const openMenu = async (page: Page) => {
  await page.locator("#account-menu-trigger").click();
  await expect(page.locator("#account-menu-panel")).toBeVisible();
};

/** One interaction once the menu is open (SC-002). */
const chooseLanguage = async (page: Page, code: "pt-BR" | "en-US") => {
  await page.locator(`#language-option-${code}`).click();
  await expect(page.locator("html")).toHaveAttribute("lang", code);
};

const armLocaleFault = async (page: Page) => {
  const token = (await page.locator("meta[name='csrf-token']").getAttribute("content")) ?? "";
  const response = await page.request.post("/__test__/account/fail-next-locale-save", { form: { _csrf_token: token } });
  expect(response.status()).toBe(204);
};

test("switching to English takes one interaction, survives a reload and a second context", async ({ page, browser }) => {
  const persona = fresh();
  await signIn(page, persona);
  await page.goto("/exercises");
  await expect(page.locator("html")).toHaveAttribute("lang", "pt-BR");

  await openMenu(page);
  await expect(page.locator("#language-option-pt-BR")).toHaveAttribute("aria-pressed", "true");
  await page.evaluate(() => ((window as unknown as { __kept: boolean }).__kept = true));
  await chooseLanguage(page, "en-US");

  await expect(page.locator("#language-option-en-US")).toHaveAttribute("aria-pressed", "true");
  await expect(page.locator("#language-control-label")).toHaveText("Language");
  // Server text follows the rejoin, with no page load.
  await expect(page.locator("#sign-out")).toHaveText("Sign out");
  expect(await page.evaluate(() => (window as unknown as { __kept?: boolean }).__kept)).toBe(true);
  await expect(page.locator("#offline-banner")).toBeHidden();

  await page.reload();
  await expect(page.locator("html")).toHaveAttribute("lang", "en-US");
  await openMenu(page);
  await expect(page.locator("#language-option-en-US")).toHaveAttribute("aria-pressed", "true");

  // A second context with a Portuguese browser signs in to the same account: English.
  const other = await browser.newContext({ locale: "pt-BR" });
  const second = await other.newPage();
  await signIn(second, persona);
  await expect(second.locator("html")).toHaveAttribute("lang", "en-US");
  await other.close();
});

test("the exercise editor keeps typed text and tablature across the switch", async ({ page }) => {
  await signIn(page, fresh());
  await openNewWithStaff(page);
  await fillExercise(page, { name: "Escala em lá", instructions: "Devagar, com metrônomo." });
  await selectCell(page, 1, 1);
  const before = await storedTablature(page);

  await openMenu(page);
  await chooseLanguage(page, "en-US");
  await expect(page.locator("#sign-out")).toHaveText("Sign out");

  await expect(page.locator("#exercise_name")).toHaveValue("Escala em lá");
  await expect(page.locator("#exercise_instructions")).toHaveValue("Devagar, com metrônomo.");
  await expect(cell(page, 1, 1)).toHaveAttribute("aria-pressed", "true");
  expect(await storedTablature(page)).toEqual(before);
});

test("a running practice timer keeps counting across the switch", async ({ page }) => {
  await page.clock.install({ time: TUESDAY_NOON });
  await signInFresh(page);
  await seedPlan(page, [{ day: 2, count: 2, duration_minutes: 5 }]);
  await openPractice(page);

  await page.locator("#practice-start").click();
  await page.clock.runFor(3_000);
  const before = await timerSeconds(page);
  expect(before).toBeLessThanOrEqual(297);

  await openMenu(page);
  await chooseLanguage(page, "en-US");
  await expect(page.locator("#language-option-en-US")).toHaveAttribute("aria-pressed", "true");
  await expect(page.locator("#practice-engine")).toHaveAttribute("data-view", "session");

  await page.clock.runFor(3_000);
  expect(await timerSeconds(page)).toBeLessThanOrEqual(before - 3);
  await expect(practiceItems(page).first()).toBeVisible();
});

test("a failed save restores the previous language with a notice", async ({ page }) => {
  await signIn(page, fresh());
  await page.goto("/exercises");
  await openMenu(page);
  await armLocaleFault(page);

  await page.locator("#language-option-en-US").click();
  await expect(page.locator("html")).toHaveAttribute("lang", "pt-BR");
  await expect(page.locator("#language-option-pt-BR")).toHaveAttribute("aria-pressed", "true");
  await expect(page.locator("#language-announcement")).toContainText("Não foi possível salvar o idioma");

  // The fault fires once: trying again works.
  await chooseLanguage(page, "en-US");
  await page.reload();
  await expect(page.locator("html")).toHaveAttribute("lang", "en-US");
});

// FR-010: facts queued while the practice session is offline survive the switch and the rejoin,
// and are delivered once.
test("offline practice facts survive a language switch and are delivered once", async ({ page, context }) => {
  await page.clock.install({ time: TUESDAY_NOON });
  await signInFresh(page);
  await seedPlan(page, [{ day: 2, count: 3, duration_minutes: 5 }]);
  await openPractice(page);

  await context.setOffline(true);
  await page.locator("#practice-complete").click();
  await page.locator("#practice-complete").click();
  await page.locator("#practice-complete").click();
  await expect(page.locator("#practice-engine")).toHaveAttribute("data-view", "summary");
  await expect(page.locator("#offline-pending")).toBeVisible();

  // The control saves nothing while offline: the choice is rolled back, the queue is untouched.
  await openMenu(page);
  await page.locator("#language-option-en-US").click();
  await page.clock.runFor(6_000);
  await expect(page.locator("#offline-pending")).toBeVisible();

  await context.setOffline(false);
  await page.clock.runFor(10_000);
  await expect(page.locator("#practice-sync")).toBeHidden();
  await expect.poll(async () => (await sessionsOn(page, TUESDAY)).length).toBe(1);
  await page.clock.runFor(30_000);
  expect(await sessionsOn(page, TUESDAY)).toHaveLength(1);
});
