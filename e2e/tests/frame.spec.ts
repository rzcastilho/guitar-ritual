import { test, expect } from "@playwright/test";
import { signIn } from "../support/auth";

// US2: navigate the frame of the internal screens.
const items = ["plan", "practice", "exercises"];

test("menu highlight moves with a non-color cue", async ({ page }) => {
  await signIn(page);
  await page.goto("/plan");
  for (const id of items) {
    await page.locator(`#nav-${id}`).click();
    await expect(page).toHaveURL(new RegExp(`/${id}$`));
    await expect(page.locator("main h1")).toBeVisible();
    await expect(page.locator("#main-nav [aria-current='page']")).toHaveCount(1);
    const current = page.locator(`#nav-${id}`);
    await expect(current).toHaveAttribute("aria-current", "page");
    const other = page.locator("#main-nav a:not([aria-current])").first();
    const weight = (l: typeof current) => l.evaluate((e) => getComputedStyle(e).fontWeight);
    expect(await weight(current)).toBe("600");
    expect(await weight(other)).toBe("500");
  }
});

test("the main navigation is labelled and in order", async ({ page }) => {
  await signIn(page);
  await expect(page.locator("#main-nav")).toHaveAttribute("aria-label", /^(Principal|Main)$/);
  await expect(page.locator("#main-nav a")).toHaveText([/^\s*(Plano|Plan)\s*$/, /^\s*(Praticar|Practice)\s*$/, /^\s*(Exercícios|Exercises)\s*$/, /^\s*(Galeria|Gallery)\s*$/, /^\s*(Progresso|Progress)\s*$/]);
});

for (const width of [320, 768, 1920]) {
  test(`menu visible and not collapsed at ${width}px`, async ({ page }) => {
    await page.setViewportSize({ width, height: 900 });
    await signIn(page);
    await page.goto("/plan");
    for (const id of items) await expect(page.locator(`#nav-${id}`)).toBeVisible();
  });
}
