import { test, expect, type Page } from "@playwright/test";
import { signInFresh } from "../support/exercises";
import { deleteAllPlans, loadStarterPlans } from "../support/gallery";

// 061 US4: "Share" on a readable plan page opens the device's share menu or copies the preferred
// address, entirely client-side. Gallery data is global, so run serially.
test.describe.configure({ mode: "serial" });
test.use({ locale: "en-US" });

const KEY = "pentatonic-starter";
const PATH = `/gallery/plans/${KEY}`;

test.beforeEach(async ({ request }) => {
  await deleteAllPlans(request);
  await loadStarterPlans(request);
});

async function openPlan(page: Page, path = PATH) {
  await page.goto(path);
  await expect(page.locator(".phx-connected").first()).toBeVisible();
  await expect(page.locator("#plan-share-button")).toBeVisible();
}

// Stubs the Web Share API; `window.__shareMode` picks the outcome: "resolve", "abort", "fail".
async function stubShare(page: Page, { canShare = true } = {}) {
  await page.addInitScript((canShareValue) => {
    const w = window as any;
    w.__shareCalls = [];
    w.__shareMode = "resolve";
    navigator.share = async (data: ShareData) => {
      w.__shareCalls.push(data);
      if (w.__shareMode === "abort") throw new DOMException("closed", "AbortError");
      if (w.__shareMode === "fail") throw new DOMException("nope", "NotAllowedError");
    };
    navigator.canShare = () => canShareValue;
  }, canShare);
}

// Replaces the clipboard so a copy is recorded, or refused, without the browser's permission prompt.
async function stubClipboard(page: Page, mode: "record" | "deny" | "absent") {
  await page.addInitScript((m) => {
    const w = window as any;
    w.__copied = [];
    if (m === "absent") {
      Object.defineProperty(navigator, "clipboard", { value: undefined, configurable: true });
      return;
    }
    Object.defineProperty(navigator, "clipboard", {
      configurable: true,
      value: {
        writeText: async (text: string) => {
          if (m === "deny") throw new DOMException("denied", "NotAllowedError");
          w.__copied.push(text);
        },
      },
    });
  }, mode);
}

const status = (page: Page) => page.locator("#plan-share-status");
const calls = (page: Page) => page.evaluate(() => (window as any).__shareCalls);
const copied = (page: Page) => page.evaluate(() => (window as any).__copied);

test("with clipboard permission the address is copied, confirmed, replaced and cleared", async ({ page, context }) => {
  await context.grantPermissions(["clipboard-read", "clipboard-write"]);
  await openPlan(page);

  const url = await page.locator("#plan-share").getAttribute("data-url");
  expect(url).toMatch(new RegExp(`${PATH}$`));

  await page.locator("#plan-share-button").click();
  await expect(status(page)).toHaveText("Link copied");
  expect(await page.evaluate(() => navigator.clipboard.readText())).toBe(url);
  await expect(page.locator("#plan-share-fallback")).toBeHidden();

  // A second press replaces the message, it does not stack another one.
  await page.locator("#plan-share-button").click();
  await expect(status(page)).toHaveText("Link copied");
  expect(await status(page).evaluate((el) => el.childNodes.length)).toBe(1);

  await expect(status(page)).toBeEmpty({ timeout: 6000 });
});

test("a press restarts the four-second timer", async ({ page }) => {
  await stubClipboard(page, "record");
  await page.clock.install();
  await openPlan(page);

  await page.locator("#plan-share-button").click();
  await expect(status(page)).toHaveText("Link copied");
  await page.clock.fastForward(3000);
  await page.locator("#plan-share-button").click();
  await page.clock.fastForward(3000);
  await expect(status(page)).toHaveText("Link copied");
  await page.clock.fastForward(1500);
  await expect(status(page)).toBeEmpty();
});

for (const mode of ["deny", "absent"] as const) {
  test(`clipboard ${mode === "deny" ? "permission denied" : "missing"} shows the field to copy by hand`, async ({ page }) => {
    await stubClipboard(page, mode);
    await openPlan(page);

    await page.locator("#plan-share-button").click();
    await expect(page.locator("#plan-share-fallback")).toBeVisible();
    await expect(page.locator("#plan-share-fallback label")).toHaveText("Couldn't copy the link");
    await expect(status(page)).toBeEmpty();

    const field = page.locator("#plan-share-url");
    await expect(field).toBeFocused();
    await expect(field).toHaveAttribute("readonly", "");
    const url = await page.locator("#plan-share").getAttribute("data-url");
    expect(await field.inputValue()).toBe(url);
    const selection = await field.evaluate((el: HTMLInputElement) => [el.selectionStart, el.selectionEnd, el.value.length]);
    expect(selection).toEqual([0, url!.length, url!.length]);
  });
}

test("the share menu gets the title and the address, and nothing else", async ({ page }) => {
  await stubShare(page);
  await stubClipboard(page, "record");
  await openPlan(page);

  await page.locator("#plan-share-button").click();
  await expect.poll(() => calls(page)).toHaveLength(1);

  const [data] = await calls(page);
  expect(Object.keys(data).sort()).toEqual(["title", "url"]);
  expect(data.url).toBe(await page.locator("#plan-share").getAttribute("data-url"));
  expect(data.title).toBe(await page.locator("#gallery-plan-title").innerText());
  expect(data.title).toBe(await page.locator("#plan-share").getAttribute("data-title"));

  // Resolved: no message, no copy, no field.
  await expect(status(page)).toBeEmpty();
  expect(await copied(page)).toEqual([]);
  await expect(page.locator("#plan-share-fallback")).toBeHidden();
});

test("closing the share menu says nothing and copies nothing", async ({ page }) => {
  await stubShare(page);
  await stubClipboard(page, "record");
  await openPlan(page);
  await page.evaluate(() => ((window as any).__shareMode = "abort"));

  await page.locator("#plan-share-button").click();
  await expect.poll(() => calls(page)).toHaveLength(1);

  await expect(status(page)).toBeEmpty();
  expect(await copied(page)).toEqual([]);
  await expect(page.locator("#plan-share-fallback")).toBeHidden();
});

test("another share error falls back to copying the address", async ({ page }) => {
  await stubShare(page);
  await stubClipboard(page, "record");
  await openPlan(page);
  await page.evaluate(() => ((window as any).__shareMode = "fail"));

  await page.locator("#plan-share-button").click();
  await expect(status(page)).toHaveText("Link copied");
  expect(await copied(page)).toEqual([await page.locator("#plan-share").getAttribute("data-url")]);
});

test("a share menu that cannot take the data falls back to copying", async ({ page }) => {
  await stubShare(page, { canShare: false });
  await stubClipboard(page, "record");
  await openPlan(page);

  await page.locator("#plan-share-button").click();
  await expect(status(page)).toHaveText("Link copied");
  expect(await calls(page)).toEqual([]);
  expect(await copied(page)).toHaveLength(1);
});

test("a plan opened from a filtered list is shared by an address with no query", async ({ page }) => {
  await stubClipboard(page, "record");
  await page.goto("/gallery?q=penta");
  await page.locator(`#gallery-plan-link-${KEY}`).click();
  await expect(page).toHaveURL(/\?q=penta/);
  await expect(page.locator("#plan-share-button")).toBeVisible();

  const url = await page.locator("#plan-share").getAttribute("data-url");
  expect(url).toMatch(new RegExp(`${PATH}$`));
  expect(url).not.toContain("?");

  await page.locator("#plan-share-button").click();
  await expect(status(page)).toHaveText("Link copied");
  expect(await copied(page)).toEqual([url]);
});

test("a signed-in reader gets the same button and address", async ({ page }) => {
  await stubClipboard(page, "record");
  await page.goto(PATH);
  const visitorUrl = await page.locator("#plan-share").getAttribute("data-url");

  await signInFresh(page);
  await page.goto(`${PATH}?level=beginner`);
  await expect(page.locator("#plan-share-button")).toBeVisible();
  expect(await page.locator("#plan-share").getAttribute("data-url")).toBe(visitorUrl);
});

test("the Portuguese address is shared by itself", async ({ page }) => {
  await page.goto(`/pt-BR${PATH}`);
  await expect(page.locator("#plan-share-button")).toHaveText("Compartilhar");
  expect(await page.locator("#plan-share").getAttribute("data-url")).toMatch(new RegExp(`/pt-BR${PATH}$`));
});

test("there is no button on a plan that is not available", async ({ page }) => {
  await page.goto("/gallery/plans/no-such-plan");
  await expect(page.locator("#gallery-unavailable, #gallery-empty, main").first()).toBeVisible();
  await expect(page.locator("#plan-share")).toHaveCount(0);
  await expect(page.locator("#plan-share-button")).toHaveCount(0);
});

test("the button works from the keyboard and shows a visible focus", async ({ page }) => {
  await stubClipboard(page, "record");
  await openPlan(page);

  const button = page.locator("#plan-share-button");
  await button.focus();
  await expect(button).toBeFocused();
  const visible = await button.evaluate((el) => {
    const s = getComputedStyle(el);
    return (s.outlineStyle !== "none" && parseFloat(s.outlineWidth) > 0) || s.boxShadow !== "none";
  });
  expect(visible).toBe(true);

  await page.keyboard.press("Enter");
  await expect(status(page)).toHaveText("Link copied");
  await page.keyboard.press("Space");
  await expect(status(page)).toHaveText("Link copied");
  expect(await copied(page)).toHaveLength(2);
});

for (const width of [320, 1440]) {
  test(`the target is at least 44 points and nothing overflows at ${width} px`, async ({ page }) => {
    await stubClipboard(page, "deny");
    await page.setViewportSize({ width, height: 900 });
    await openPlan(page);

    const box = await page.locator("#plan-share-button").boundingBox();
    expect(box!.width).toBeGreaterThanOrEqual(44);
    expect(box!.height).toBeGreaterThanOrEqual(44);

    // The field is the widest thing Share can add: open it before measuring the page.
    await page.locator("#plan-share-button").click();
    await expect(page.locator("#plan-share-url")).toBeVisible();
    const overflow = await page.evaluate(() => document.documentElement.scrollWidth - document.documentElement.clientWidth);
    expect(overflow).toBeLessThanOrEqual(0);
  });
}

test("pressing Share sends nothing to the server", async ({ page }) => {
  await stubClipboard(page, "record");
  await openPlan(page);

  const requests: string[] = [];
  page.on("request", (request) => requests.push(request.url()));
  // Record what the open LiveView socket sends from now on.
  const instrumented = await page.evaluate(() => {
    const conn = (window as any).liveSocket?.socket?.conn;
    (window as any).__sent = [];
    if (!conn) return false;
    const original = conn.send.bind(conn);
    conn.send = (data: string) => ((window as any).__sent.push(data), original(data));
    return true;
  });
  expect(instrumented).toBe(true);

  await page.locator("#plan-share-button").click();
  await expect(status(page)).toHaveText("Link copied");

  const sent = (await page.evaluate(() => (window as any).__sent)) as string[];
  expect(sent.filter((frame) => !frame.includes("heartbeat"))).toEqual([]);
  expect(requests).toEqual([]);
});
