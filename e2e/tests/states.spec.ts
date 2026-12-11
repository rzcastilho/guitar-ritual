import { test, expect, type Page } from "@playwright/test";
import { signIn } from "../support/auth";

// 010 US4: one shared layer of interaction states (contracts/styles.md § 6).
const style = (page: Page, selector: string, props: string[]) =>
  page.locator(selector).first().evaluate((el, ps) => {
    const s = getComputedStyle(el);
    return Object.fromEntries(ps.map((p) => [p, s.getPropertyValue(p)]));
  }, props);

test("focus ring shows under keyboard modality and not after a pointer click", async ({ page }) => {
  await page.goto("/sign-in");
  await page.keyboard.press("Tab");
  await page.keyboard.press("Tab");
  await page.keyboard.press("Tab");
  await expect(page.locator("#google-sign-in")).toBeFocused();
  expect(parseFloat((await style(page, "#google-sign-in", ["outline-width"]))["outline-width"])).toBeGreaterThanOrEqual(2);

  await signIn(page, { sub: "e2e-states-focus" });
  await page.goto("/plan");
  await page.locator("#account-menu-trigger").click();
  await page.locator("#account-menu-trigger").click();
  const pointer = await style(page, "#account-menu-trigger", ["outline-style"]);
  expect(pointer["outline-style"]).toBe("none");
});

test("hover moves one surface step; primary lightens", async ({ page }) => {
  await signIn(page, { sub: "e2e-states-hover" });
  await page.goto("/exercises");
  const nav = page.locator("#nav-plan");
  const before = (await style(page, "#nav-plan", ["background-color"]))["background-color"];
  await nav.hover();
  await page.waitForTimeout(200);
  const after = (await style(page, "#nav-plan", ["background-color"]))["background-color"];
  expect(after).not.toBe(before);

  const primary = page.locator(".action-link, .primary-button").first();
  const rest = (await style(page, ".action-link, .primary-button", ["background-color"]))["background-color"];
  await primary.hover();
  await page.waitForTimeout(200);
  const hover = (await style(page, ".action-link, .primary-button", ["background-color"]))["background-color"];
  expect(hover).not.toBe(rest);
});

test("navigation marks the current item by weight 600; chips keep their text (02 § 2)", async ({ page }) => {
  await signIn(page, { sub: "e2e-states-selected" });
  await page.goto("/plan");
  const current = await style(page, "#nav-plan", ["font-weight"]);
  const other = await style(page, "#nav-practice", ["font-weight"]);
  expect(current["font-weight"]).toBe("600");
  expect(other["font-weight"]).toBe("500");

  await page.goto("/exercises/new");
  const chip = (await page.locator(".category-option:not(:has(input:checked))").first().elementHandle())!;
  const unselected = (await chip.evaluate((el) => getComputedStyle(el).fontWeight));
  expect(unselected).toBe("500");
  await (await chip.$("input"))!.check();
  expect(await chip.evaluate((el) => getComputedStyle(el).fontWeight)).toBe("500");
  expect(await chip.evaluate((el) => getComputedStyle(el).borderTopColor)).not.toBe(
    await page.locator(".category-option:not(:has(input:checked))").first().evaluate((el) => getComputedStyle(el).borderTopColor),
  );
});

test("disabled controls are dimmed with a default cursor and no hover change", async ({ page }) => {
  await page.goto("/sign-in");
  await page.evaluate(() => {
    document.body.insertAdjacentHTML("beforeend", '<button id="d" class="secondary-button" disabled>x</button>');
  });
  const rest = await style(page, "#d", ["opacity", "cursor", "background-color"]);
  expect(rest.opacity).toBe("0.45");
  expect(rest.cursor).toBe("default");
  await page.locator("#d").hover({ force: true });
  expect((await style(page, "#d", ["background-color"]))["background-color"]).toBe(rest["background-color"]);
});

test("transitions last 120 ms, or none with reduced motion", async ({ page }) => {
  await signIn(page, { sub: "e2e-states-motion" });
  await page.goto("/plan");
  expect((await style(page, "#nav-practice", ["transition-duration"]))["transition-duration"]).toBe("0.12s");
  await page.emulateMedia({ reducedMotion: "reduce" });
  expect((await style(page, "#nav-practice", ["transition-duration"]))["transition-duration"]).toBe("0s");
});
