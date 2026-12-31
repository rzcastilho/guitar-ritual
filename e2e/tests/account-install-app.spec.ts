import { test, expect, type Page } from "@playwright/test";
import AxeBuilder from "@axe-core/playwright";
import { signIn } from "../support/auth";
import { expectNoPageHScroll } from "../support/layout";

// 064 US2: the "Install app" entry of the account menu: its place, its three states (prompt,
// manual, hidden), keyboard use, language and accessibility (FR-005..FR-008, FR-017, SC-004, SC-009).

const trigger = "#account-menu-trigger";
const panel = "#account-menu-panel";
const entry = "#account-install";
const button = "#account-install-button";
const help = "#account-install-help";

const persona = (name: string) => ({ sub: `install-app-${name}-${Date.now()}`, name: "Install Tester", email: `install-app-${name}-${Date.now()}@example.test` });

/** Lets the test hand the page a fake `beforeinstallprompt` offer at a moment of its choice. */
async function installOfferStub(page: Page) {
  await page.addInitScript(() => {
    const w = window as unknown as Record<string, unknown>;
    w.__promptCalls = 0;
    w.__fireOffer = (outcome: "accepted" | "dismissed") => {
      const offer = new Event("beforeinstallprompt", { cancelable: true }) as Event & { prompt: () => Promise<void>; userChoice: Promise<{ outcome: string }> };
      offer.prompt = async () => {
        (w.__promptCalls as number)++;
        if (outcome === "accepted") window.dispatchEvent(new Event("appinstalled"));
      };
      offer.userChoice = Promise.resolve({ outcome });
      window.dispatchEvent(offer);
    };
  });
}

const promptCalls = (page: Page) => page.evaluate(() => (window as unknown as { __promptCalls: number }).__promptCalls);
const fireOffer = (page: Page, outcome: "accepted" | "dismissed") => page.evaluate((o) => (window as unknown as { __fireOffer: (o: string) => void }).__fireOffer(o), outcome);

async function openMenu(page: Page) {
  if (await page.locator(panel).isHidden()) await page.locator(trigger).click();
  await expect(page.locator(panel)).toBeVisible();
}

test("the entry sits between Sign-in methods and Export my data", async ({ page }) => {
  await signIn(page, persona("order"));
  await openMenu(page);

  const ids = await page.locator(`${panel} [id]`).evaluateAll((nodes) => nodes.map((node) => node.id));
  const install = ids.indexOf("account-install");
  expect(install).toBeGreaterThan(-1);
  expect(ids[install - 1]).toBe("account-sign-in-methods-link");
  expect(ids.indexOf("account-export-link")).toBeGreaterThan(install);
});

test("prompt mode: the entry starts the browser dialog once and hides after the install", async ({ page }) => {
  await installOfferStub(page);
  await signIn(page, persona("prompt"));
  await openMenu(page);

  await fireOffer(page, "accepted");
  await expect(page.locator(entry)).toBeVisible();
  await expect(page.locator(button)).not.toHaveAttribute("aria-expanded", /.*/);
  await expect(page.locator(help)).toBeHidden();

  await page.locator(button).click();
  await expect(page.locator(entry)).toBeHidden();
  expect(await promptCalls(page)).toBe(1);
});

test("prompt mode: a dismissed dialog keeps the entry, which then explains the steps", async ({ page }) => {
  await installOfferStub(page);
  await signIn(page, persona("dismiss"));
  await openMenu(page);

  await fireOffer(page, "dismissed");
  await page.locator(button).click();
  await expect(page.locator(entry)).toBeVisible();
  expect(await promptCalls(page)).toBe(1);

  await expect(page.locator(button)).toHaveAttribute("aria-expanded", "false");
  await page.locator(button).click();
  await expect(page.locator(help)).toBeVisible();
  expect(await promptCalls(page)).toBe(1);
});

test("manual mode: the keyboard toggles the panel, Escape closes the menu and collapses it", async ({ page }) => {
  await signIn(page, persona("manual"));
  await openMenu(page);

  await expect(page.locator(entry)).toBeVisible();
  await expect(page.locator(button)).toHaveAttribute("aria-expanded", "false");
  await expect(page.locator(help)).toBeHidden();
  expect(await page.locator(`${help} ol > li`).count()).toBe(3);

  await page.locator(button).focus();
  await page.keyboard.press("Enter");
  await expect(page.locator(button)).toHaveAttribute("aria-expanded", "true");
  await expect(page.locator(help)).toBeVisible();
  await expect(page.locator(button)).toBeFocused();

  await page.keyboard.press("Space");
  await expect(page.locator(button)).toHaveAttribute("aria-expanded", "false");
  await expect(page.locator(help)).toBeHidden();
  await expect(page.locator(button)).toBeFocused();

  await page.keyboard.press("Enter");
  await expect(page.locator(help)).toBeVisible();
  await page.keyboard.press("Escape");
  await expect(page.locator(panel)).toBeHidden();
  await expect(page.locator(trigger)).toBeFocused();

  await page.locator(trigger).click();
  await expect(page.locator(help)).toBeHidden();
  await expect(page.locator(button)).toHaveAttribute("aria-expanded", "false");
});

test("the entry is hidden in an installed window (display-mode: standalone)", async ({ page }) => {
  await page.addInitScript(() => {
    const original = window.matchMedia.bind(window);
    window.matchMedia = (query: string) =>
      query.replace(/\s/g, "") === "(display-mode:standalone)"
        ? ({ matches: true, media: query, onchange: null, addEventListener() {}, removeEventListener() {}, addListener() {}, removeListener() {}, dispatchEvent: () => false } as MediaQueryList)
        : original(query);
  });
  await signIn(page, persona("standalone"));
  await openMenu(page);

  await expect(page.locator(entry)).toBeHidden();
  await expect(page.locator(button)).toBeHidden();
});

test("the panel text follows the language", async ({ page }) => {
  await signIn(page, persona("language"));
  await openMenu(page);
  await page.locator("#language-option-en-US").click();
  await expect(page.locator("html")).toHaveAttribute("lang", "en-US");
  await openMenu(page);
  await page.locator(button).click();
  await expect(page.locator(help)).toContainText("Add to Home Screen");

  await page.locator("#language-option-pt-BR").click();
  await expect(page.locator("html")).toHaveAttribute("lang", "pt-BR");
  await openMenu(page);
  await expect(page.locator(button)).toHaveText("Instalar o app");
  // The explanation stays open through the re-render: the hook re-applies its state.
  await expect(page.locator(button)).toHaveAttribute("aria-expanded", "true");
  await expect(page.locator(help)).toBeVisible();
  await expect(page.locator(help)).toContainText("Adicionar à Tela de Início");
});

test("the open panel has no axe violations and no overflow at 320 and 1440, in both themes and languages", async ({ page }) => {
  await signIn(page, persona("axe"));

  for (const language of ["en-US", "pt-BR"]) {
    await openMenu(page);
    await page.locator(`#language-option-${language}`).click();
    await expect(page.locator("html")).toHaveAttribute("lang", language);

    for (const theme of ["dark", "light"]) {
      await openMenu(page);
      await page.locator(`#theme-option-${theme}`).click();
      await expect(page.locator("html")).toHaveAttribute("data-theme", theme);

      for (const width of [320, 1440]) {
        await page.setViewportSize({ width, height: 900 });
        await openMenu(page);
        if ((await page.locator(button).getAttribute("aria-expanded")) !== "true") await page.locator(button).click();
        await expect(page.locator(help)).toBeVisible();

        const box = await page.locator(help).boundingBox();
        const menu = await page.locator(panel).boundingBox();
        expect(box && menu && box.x >= menu.x - 0.5 && box.x + box.width <= menu.x + menu.width + 0.5, `${language} ${theme} ${width}: help inside the menu`).toBe(true);
        await expectNoPageHScroll(page);

        const results = await new AxeBuilder({ page }).analyze();
        expect(results.violations, `${language} ${theme} ${width}`).toEqual([]);
      }
    }
  }
});
