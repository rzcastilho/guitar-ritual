import { readFileSync } from "node:fs";
import { clearTrial } from "./billing";
import { resolve } from "node:path";
import { expect, type APIRequestContext, type Page } from "@playwright/test";
import { addShape } from "./chords";
import { fillExercise, openNewExercise, saveExercise } from "./exercises";
import { deleteAllPlans, editPlanBlock, loadStarterPlans, publishPlan, teamWithdraw } from "./gallery";
import { newAddress, otherDeviceLink, openNameStep, ownPlace, requestLink } from "./email-sign-in";
import { seedPlan } from "./plans";
import { POSITION_5_AND_LEGATO, addTablature } from "./tablature";
import { TUESDAY_NOON } from "./practice";
import { audioItem, clip, diagram, loadTemplates, mintTeamToken, openTemplateView, template, variation } from "./templates";

// The runtime conformance audit of constitution Principle VIII, rule 2 (issue #59 § N). Token
// checks on the stylesheet cannot see how components are put together; this audit reads the
// rendered page instead. Every route of the `06-screens.md` registry runs it, in both themes, at
// 1440 and 320 (`gallery-conformance-audit.spec.ts`).

/** The routes of the registry table in `docs/system-design/06-screens.md` § 2. */
export function registryRoutes(): string[] {
  const doc = readFileSync(resolve(__dirname, "../../docs/system-design/06-screens.md"), "utf8");
  const table = doc.split("## 2. Screens")[1].split("### Landing scope cuts")[0];
  return table
    .split("\n")
    .filter((line) => line.startsWith("| "))
    .slice(1)
    .flatMap((line) => {
      const route = line.split("|")[4] ?? "";
      const paths = Array.from(route.matchAll(/`([^`]+)`/g), (match) => match[1]);
      // The error pages have no route of their own; the row names the status codes.
      if (/404 and 500/.test(route)) paths.push("404", "500");
      return paths;
    });
}

// Text that may be uppercase (04 § 5.2): overlines, eyebrows and the avatar initials.
const UPPERCASE_ALLOWED = ["#practice-overline", ".landing-eyebrow", ".avatar-initials", ".overline"];

// Where the danger colour is allowed: an armed destructive control, a field or region in error,
// and the error notice (02 § 1.4, § 3, § 8).
const DANGER_ALLOWED = [
  "[data-armed]",
  "[data-armed='true']",
  "[aria-invalid='true']",
  ".field-error",
  ".notice-error",
  "[role='alert']",
  "[data-state='error']",
  // The armed confirmation inside the withdraw panel (06 § 2).
  "#plan-withdraw-confirm",
];

// Text sized with a clamp between two tokens (019 R-03), so its computed size lies between them.
const FLUID_TEXT = [".landing-hero-title", ".landing-section-title", ".landing-stat-value", ".landing-closing-title", ".avatar-initials"];

// Third-party brand constraints documented in the design system: the Google button keeps Google's
// own neutral colours (02 § 8, 03 § 19).
const BRAND_EXEMPT = [".google-button"];

// Pages that may show more than one accent fill in one viewport, each recorded in `06-screens.md`.
const ACCENT_EXCEPTIONS: Record<string, number> = {
  // The session's "Start" and the tuner well's "Start tuner" are both primary actions of their own
  // region (043 R-13); the deviation is recorded in 06-screens.md. The recorder's "Record" button is
  // not an accent fill (044 R-18), so the allowance stays at two.
  "/practice": 2,
};

// Elements whose padding and gaps are geometry, not layout spacing. Each entry names the design doc
// section that records it.
const SPACING_EXEMPT = [
  // Tablature and fretboard cells are sized by --fm-size-tab-* / --fm-size-fretboard-* (03 § 13, § 14).
  ".tab-cell",
  ".tablature",
  ".tab-editor",
  ".fretboard",
  ".fretboard-diagram",
  // Chord diagrams are drawn at fixed proportions (03 § 15).
  ".chord-diagram",
  ".chord-card-diagram",
  // An inline text link keeps its 44 px hit area through vertical padding computed from the line
  // height, so the value is not a token (018 R-16, 02 § 6.5).
  ".inline-link",
  // Landing illustrations are artwork (03 § 25.2).
  ".landing-illustration",
  ".landing-mock",
];

export type Failure = { check: string; selector: string; value: string; expected: string };

export type AuditFindings = {
  radiusFailures: Failure[];
  spacingFailures: Failure[];
  wellFailures: Failure[];
  titleFailures: Failure[];
  untokenedColors: string[];
  untokenedSizes: string[];
  accentFills: string[];
  dangerAtRest: string[];
  headings: number;
  unlabelled: string[];
  uppercase: string[];
  backLink: string[];
};

/** Reads the page as rendered and returns every departure from the four rules. */
export async function readConformance(page: Page): Promise<AuditFindings> {
  // Let running transitions and animations end first, so colours and sizes are read at rest. The
  // wait is capped; after 2 s the page is read as it is.
  await page.evaluate(() =>
    Promise.race([
      Promise.all(document.getAnimations().map((a) => a.finished.catch(() => undefined))),
      new Promise((done) => setTimeout(done, 2000)),
    ]),
  );
  return page.evaluate(
    ({ uppercaseAllowed, dangerAllowed, fluidText, brandExempt, spacingExempt }) => {
      const root = getComputedStyle(document.documentElement);
      const tokenNames: string[] = [];
      for (const sheet of Array.from(document.styleSheets)) {
        let rules: CSSRuleList;
        try {
          rules = sheet.cssRules;
        } catch {
          continue;
        }
        for (const rule of Array.from(rules)) {
          const style = (rule as CSSStyleRule).style;
          if (!style) continue;
          for (const name of Array.from(style)) if (name.startsWith("--fm-")) tokenNames.push(name);
        }
      }

      // A computed colour as its red, green and blue channels (0-255) and its alpha. A token mixed
      // with transparent (a translucent bar, a tint) keeps the token's channels, so it still counts.
      const channels = (value: string) => {
        const numbers = (value.match(/[\d.]+/g) ?? []).map(Number);
        const srgb = value.startsWith("color(srgb");
        const [r, g, b] = srgb ? numbers.slice(0, 3).map((n) => n * 255) : numbers.slice(0, 3);
        const alpha = numbers.length > 3 ? numbers[3] : 1;
        return { key: [r, g, b].map((n) => Math.round(n)).join(","), alpha };
      };

      // Resolve each colour token the way the browser computes it, so the comparison is exact.
      const probe = document.createElement("span");
      document.body.appendChild(probe);
      const tokenChannels = new Set<string>();
      for (const name of new Set(tokenNames.filter((n) => n.startsWith("--fm-color-")))) {
        probe.style.color = `var(${name})`;
        tokenChannels.add(channels(getComputedStyle(probe).color).key);
      }
      const colors = {
        has(value: string) {
          const { key, alpha } = channels(value);
          return alpha === 0 || tokenChannels.has(key);
        },
      };
      probe.style.color = "var(--fm-color-accent-default)";
      const accent = getComputedStyle(probe).color;
      probe.style.color = "var(--fm-color-text-danger)";
      const danger = getComputedStyle(probe).color;
      probe.remove();

      const sizes = new Set(
        Array.from(new Set(tokenNames.filter((n) => n.startsWith("--fm-font-size-"))))
          .map((n) => parseFloat(root.getPropertyValue(n)))
          .filter((n) => !Number.isNaN(n)),
      );

      const visible = (e: Element) => {
        const r = e.getBoundingClientRect();
        const s = getComputedStyle(e);
        return r.width > 0 && r.height > 0 && s.visibility !== "hidden" && e.checkVisibility();
      };
      const name = (e: Element) => e.outerHTML.slice(0, 80);
      const decorative = (e: Element) =>
        !!e.closest("[aria-hidden='true'], svg, .sr-only, .skip-link, iframe") || brandExempt.some((sel) => e.closest(sel));

      const elements = Array.from(document.body.querySelectorAll("*")).filter((e) => visible(e) && !decorative(e));
      const hasText = (e: Element) =>
        Array.from(e.childNodes).some((n) => n.nodeType === Node.TEXT_NODE && (n.textContent ?? "").trim() !== "");

      const untokenedColors: string[] = [];
      const untokenedSizes: string[] = [];
      const uppercase: string[] = [];
      const dangerAtRest: string[] = [];
      for (const e of elements) {
        const s = getComputedStyle(e);
        if (hasText(e) && !colors.has(s.color)) untokenedColors.push(`${name(e)} color ${s.color}`);
        if (!colors.has(s.backgroundColor)) untokenedColors.push(`${name(e)} background ${s.backgroundColor}`);
        if (parseFloat(s.borderTopWidth) > 0 && !colors.has(s.borderTopColor) && s.borderTopStyle !== "none")
          untokenedColors.push(`${name(e)} border ${s.borderTopColor}`);
        if (hasText(e) && !sizes.has(parseFloat(s.fontSize)) && !fluidText.some((sel) => e.closest(sel)))
          untokenedSizes.push(`${name(e)} ${s.fontSize}`);
        if (hasText(e) && s.textTransform === "uppercase" && !uppercaseAllowed.some((sel) => e.closest(sel)))
          uppercase.push(name(e));
        const usesDanger = (hasText(e) && s.color === danger) || s.backgroundColor === danger || (parseFloat(s.borderTopWidth) > 0 && s.borderTopColor === danger);
        if (usesDanger && !dangerAllowed.some((sel) => e.closest(sel))) dangerAtRest.push(name(e));
      }

      const accentFills = Array.from(document.querySelectorAll("a, button, input[type='submit']"))
        .filter(visible)
        .filter((e) => {
          const r = e.getBoundingClientRect();
          return r.bottom > 0 && r.top < window.innerHeight && getComputedStyle(e).backgroundColor === accent;
        })
        .map(name);

      const unlabelled = Array.from(document.querySelectorAll("input, select, textarea"))
        .filter((e) => (e as HTMLInputElement).type !== "hidden" && visible(e) && !decorative(e))
        .filter((e) => {
          const field = e as HTMLInputElement;
          const labels = Array.from(field.labels ?? []).filter(visible);
          const labelledBy = (field.getAttribute("aria-labelledby") ?? "")
            .split(" ")
            .map((id) => document.getElementById(id))
            .filter((l): l is HTMLElement => !!l && visible(l));
          // A radio or checkbox inside a visible fieldset whose legend names the group is labelled by
          // its own wrapping label (a chip), so `labels` covers it.
          return labels.length === 0 && labelledBy.length === 0;
        })
        .map(name);

      const backLink: string[] = [];
      const h1 = document.querySelector("h1");
      for (const link of Array.from(document.querySelectorAll(".back-link")).filter(visible)) {
        if (!h1 || !visible(h1)) break;
        const l = link.getBoundingClientRect();
        const h = h1.getBoundingClientRect();
        if (l.bottom > h.top + 1) backLink.push(`${name(link)} is not above the h1`);
        if (h.top - l.bottom > 32) backLink.push(`${name(link)} is ${Math.round(h.top - l.bottom)} above the h1`);
        if (Math.abs(l.left - h.left) > 2) backLink.push(`${name(link)} starts at ${Math.round(l.left)}, the h1 at ${Math.round(h.left)}`);
      }

      // Resolve a length token the way the browser computes it.
      const lengths = (prefix: string) => {
        const values = new Set<number>();
        for (const n of new Set(tokenNames.filter((t) => t.startsWith(prefix)))) {
          probe.style.width = `var(${n})`;
          const v = parseFloat(getComputedStyle(probe).width);
          if (!Number.isNaN(v)) values.add(v);
        }
        return values;
      };
      document.body.appendChild(probe);
      probe.style.position = "absolute";
      probe.style.visibility = "hidden";
      const radii = lengths("--fm-radius-");
      const spaces = lengths("--fm-space-");
      const sizes2 = lengths("--fm-size-");
      const tokenPx = (token: string, prop: "width") => {
        probe.style[prop] = `var(${token})`;
        return parseFloat(getComputedStyle(probe)[prop]);
      };
      const wellRadius = tokenPx("--fm-radius-lg", "width");
      const wellPad = tokenPx("--fm-space-9", "width");
      probe.style.color = "var(--fm-color-bg-page)";
      const pageBg = getComputedStyle(probe).color;
      probe.style.color = "var(--fm-color-border-subtle)";
      const subtleBorder = getComputedStyle(probe).color;
      probe.remove();

      const selectorOf = (e: Element) => {
        const cls = Array.from(e.classList).slice(0, 2).map((c) => `.${c}`).join("");
        return `${e.tagName.toLowerCase()}${e.id ? `#${e.id}` : ""}${cls}`;
      };
      const spaceOk = (px: number) => {
        if (px === 0 || spaces.has(px) || sizes2.has(px)) return true;
        for (const a of spaces) for (const b of spaces) if (Math.abs(a + b - px) < 0.01) return true;
        return false;
      };
      const radiusFailures: Failure[] = [];
      const spacingFailures: Failure[] = [];
      const wellFailures: Failure[] = [];
      for (const e of elements) {
        const s = getComputedStyle(e);
        const sel = selectorOf(e);
        for (const prop of ["borderTopLeftRadius", "borderTopRightRadius", "borderBottomRightRadius", "borderBottomLeftRadius"] as const) {
          const raw = s[prop].split(" ")[0];
          const px = parseFloat(raw);
          if (raw.endsWith("%") ? px !== 50 : !(px === 0 || radii.has(px)))
            radiusFailures.push({ check: "radius", selector: sel, value: `${prop} ${s[prop]}`, expected: "0, 50% or a --fm-radius-* value" });
        }
        if (spacingExempt.some((x) => e.closest(x))) continue;
        const sides = ["paddingTop", "paddingRight", "paddingBottom", "paddingLeft"] as const;
        const flex = s.display.includes("flex") || s.display.includes("grid");
        const gaps = flex ? (["rowGap", "columnGap"] as const) : [];
        for (const prop of [...sides, ...gaps]) {
          const raw = s[prop];
          const px = raw === "normal" ? 0 : parseFloat(raw);
          if (!spaceOk(px)) spacingFailures.push({ check: "spacing", selector: sel, value: `${prop} ${raw}`, expected: "a --fm-space-* value or a sum of two" });
        }
        if (e.matches(".well, .practice-tool-well")) {
          const bad = (value: string, expected: string) => wellFailures.push({ check: "well", selector: sel, value, expected });
          if (s.backgroundColor !== pageBg) bad(`background ${s.backgroundColor}`, "bg.page");
          if (!(parseFloat(s.borderTopWidth) > 0) || s.borderTopColor !== subtleBorder) bad(`border ${s.borderTopWidth} ${s.borderTopColor}`, "border.subtle, width > 0");
          for (const prop of ["borderTopLeftRadius", "borderTopRightRadius", "borderBottomRightRadius", "borderBottomLeftRadius"] as const)
            if (parseFloat(s[prop]) !== wellRadius) bad(`${prop} ${s[prop]}`, "radius.lg");
          for (const prop of sides) if (parseFloat(s[prop]) !== wellPad) bad(`${prop} ${s[prop]}`, "space-9");
        }
      }
      const titleFailures: Failure[] = [];
      if (document.title.trim() === "" || /(^|\s)[a-z_]+(\.[a-z0-9_]+)+(\s|$)/.test(document.title))
        titleFailures.push({ check: "title", selector: "title", value: document.title, expected: "a translated, non-empty title" });

      return {
        radiusFailures,
        spacingFailures,
        wellFailures,
        titleFailures,
        untokenedColors,
        untokenedSizes,
        accentFills,
        dangerAtRest,
        headings: document.querySelectorAll("h1").length,
        unlabelled,
        uppercase,
        backLink,
      };
    },
    { uppercaseAllowed: UPPERCASE_ALLOWED, dangerAllowed: DANGER_ALLOWED, fluidText: FLUID_TEXT, brandExempt: BRAND_EXEMPT, spacingExempt: SPACING_EXEMPT },
  );
}

/** Fails on any departure from the four rules on the page as it is now. */
export async function expectConformant(page: Page, route: string) {
  const findings = await readConformance(page);
  expect.soft(findings.untokenedColors, "colours that resolve to no token").toEqual([]);
  expect.soft(findings.untokenedSizes, "font sizes that resolve to no token").toEqual([]);
  expect.soft(findings.accentFills.length, `accent fills in view: ${findings.accentFills.join(" | ")}`).toBeLessThanOrEqual(ACCENT_EXCEPTIONS[route] ?? 1);
  expect.soft(findings.dangerAtRest, "danger colour at rest").toEqual([]);
  expect.soft(findings.headings, "h1 count").toBe(1);
  expect.soft(findings.unlabelled, "fields with no visible label").toEqual([]);
  expect.soft(findings.uppercase, "uppercase text not documented").toEqual([]);
  expect.soft(findings.backLink, "back link placement").toEqual([]);
  expect.soft(findings.radiusFailures, "corner radii outside the tokens").toEqual([]);
  expect.soft(findings.spacingFailures, "padding and gaps outside the tokens").toEqual([]);
  expect.soft(findings.wellFailures, "wells off the documented style").toEqual([]);
  expect.soft(findings.titleFailures, "document title").toEqual([]);
}

/** Checks only the document title; used by the pass over both languages. */
export async function expectTitle(page: Page) {
  const findings = await readConformance(page);
  expect.soft(findings.titleFailures, "document title").toEqual([]);
}

/** The starter plan the gallery routes of the registry are visited with. */
export const PLAN_KEY = "pentatonic-starter";

export type Visit = {
  signedIn: boolean;
  open: (page: Page, ids: Ids) => Promise<string>;
  also?: (ids: Ids) => string[];
  // Puts the opened page in the state to audit (e.g. a confirmation open); runs after each load.
  prepare?: (page: Page, path: string, ids: Ids) => Promise<void>;
  // The `Ids` the route reads (open, also, prepare); the per-route title test seeds only these. Absent: none.
  needs?: (keyof Ids)[];
};
export type Ids = {
  planId: string;
  exerciseId: string;
  templateKey: string;
  templateId: string;
  publishPlanId: string;
  publishedPlanId: string;
  publicationId: string;
  publicationRef: string;
  teamWithdrawnPlanId: string;
  teamChangedPlanId: string;
};

/** 049: the read-only switcher of an exercise with two tablatures is drawn with two tabs. */
async function expectSwitcher(page: Page, selector: string) {
  await expect(page.locator(selector)).toBeVisible();
  await expect(page.locator(`${selector} [role=tab]`)).toHaveCount(2);
}

/** Opens the sales (spec 070 test route); the CSRF token is on any page of the signed-in session. */
async function openSales(page: Page) {
  const csrf = (await page.locator("meta[name='csrf-token']").getAttribute("content")) ?? "";
  const response = await page.request.post("/__test__/sales", { form: { open: "true", _csrf_token: csrf } });
  expect([200, 204]).toContain(response.status());
  await clearTrial(page);
}

// 071: an account that paid by card, so the Subscription screen and its receipt have something to
// show. The shop is opened for the purchase; the simulator's page pays at once.
async function subscribeByCard(page: Page) {
  await openSales(page);
  await page.goto("/account/pro?plan=monthly&brazil=0");
  await page.locator("#age-confirmed").check();
  await page.locator("#continue-to-payment").click();
  await expect(page).toHaveURL(/\/__simulated_payments\/checkout\//);
  await page.locator("#sim-pay").click();
  await expect(page.locator("#payment-confirmation")).toBeVisible({ timeout: 60_000 });
}

// How the audit reaches each registry route. A registry route with no entry fails the suite.
export const VISITS: Record<string, Visit> = {
  "/": { signedIn: false, open: async () => "/" },
  "/sign-in": { signedIn: false, open: async () => "/sign-in", also: () => ["/sign-in?link=expired"] },
  // 066: the page that answers a request for a link (the request is made here, in the page's own place).
  "/sign-in/email/sent": {
    signedIn: false,
    open: async (page) => {
      await page.context().clearCookies();
      await ownPlace(page);
      await requestLink(page, newAddress("sent"));
      return "/sign-in/email/sent";
    },
  },
  // 066: the confirmation of a link asked for in another browser (reading it uses nothing, so the
  // audit may load it eight times) and, as the second path, the one page of a link that works no more.
  // The Google-account state renders once per link and has its own test in the audit spec.
  "/auth/email/open": {
    signedIn: false,
    open: async (page) => {
      await page.context().clearCookies();
      const browser = page.context().browser()!;
      return otherDeviceLink(browser, page.request);
    },
    also: () => ["/auth/email/open?token=garbled"],
  },
  "/account/name": { signedIn: false, open: async (page) => openNameStep(page, page.request) },
  "/terms": { signedIn: false, open: async () => "/terms" },
  "/privacy": { signedIn: false, open: async () => "/privacy" },
  "/pt-BR": { signedIn: false, open: async () => "/pt-BR" },
  "/pt-BR/terms": { signedIn: false, open: async () => "/pt-BR/terms" },
  "/pt-BR/privacy": { signedIn: false, open: async () => "/pt-BR/privacy" },
  "/offline": { signedIn: false, open: async () => "/offline" },
  "404": { signedIn: false, open: async () => "/this-path-does-not-exist" },
  "500": { signedIn: false, open: async () => "/__test__/boom" },
  "/plan": { signedIn: true, open: async () => "/plan" },
  // The unpublished plan, then (038) the published one with the withdraw confirmation open.
  "/plan/:id": {
    signedIn: true,
    open: async (_page, ids) => `/plan/${ids.planId}`,
    also: (ids) => [`/plan/${ids.publishedPlanId}`, `/plan/${ids.teamWithdrawnPlanId}`, `/plan/${ids.teamChangedPlanId}`],
    needs: ["planId", "publishedPlanId", "teamWithdrawnPlanId", "teamChangedPlanId"],
    prepare: async (page, path, ids) => {
      if (path.endsWith(ids.publishedPlanId)) {
        await expect(page.locator(".phx-connected").first()).toBeVisible();
        await page.locator("#plan-withdraw").click();
        await expect(page.locator("#plan-withdraw-panel")).toBeVisible();
      }
      // The pointer rests where the withdraw button was, and with the plan switcher (054) the
      // header grows, so "Practice today" can land under it; move it away so its hover colour is
      // not read.
      await page.mouse.move(0, 0);
    },
  },
  "/plans": { signedIn: true, open: async () => "/plans" },
  // WEEK has blocks on Monday to Wednesday only: on any other day /practice is the rest-day page and
  // the tool wells are never audited, so the visit runs on a Tuesday and waits for the wells.
  "/practice": {
    signedIn: true,
    needs: ["planId"],
    open: async (page) => {
      await page.clock.install({ time: TUESDAY_NOON });
      return "/practice";
    },
    prepare: async (page) => {
      await expect(page.locator(".practice-tool-well").first()).toBeVisible();
      // 049: the exercises carry two tablatures; audit the switcher with the second one selected.
      await expectSwitcher(page, "#practice-tablature-switcher");
      await page.locator("#practice-tablature-tab-1").click();
      await expect(page.locator("#practice-tablature-tab-1")).toHaveAttribute("aria-selected", "true");
    },
  },
  "/exercises": { signedIn: true, open: async () => "/exercises" },
  // A chord added to the list shows the chord section in its populated state, and (049) a second
  // tablature shows the tab strip with two tabs.
  "/exercises/new": {
    signedIn: true,
    open: async () => "/exercises/new",
    prepare: async (page) => {
      await expect(page.locator(".phx-connected").first()).toBeVisible();
      await addShape(page, "C", "maj");
      await expect(page.locator("#chord-cards .chord-card")).toHaveCount(1);
      await addTablature(page, "blank");
      await expect(page.locator("#tablature-tabs [role=tab]")).toHaveCount(2);
      // 042: the chosen suggested shape pressed, then the intervals label mode on the card box.
      await page.locator("#chord-labels-intervals").click();
      await expect(page.locator("#chord-labels-intervals")).toHaveAttribute("aria-pressed", "true");
      // The pointer rests on "Add chord"; move it away so its hover colour is not read.
      await page.mouse.move(0, 0);
    },
  },
  // The own exercise and, as a second audited visit, the library view of a template with material.
  "/exercises/:id": {
    signedIn: true,
    open: async (_page, ids) => `/exercises/${ids.exerciseId}`,
    also: (ids) => [`/exercises/${ids.templateId}`],
    needs: ["exerciseId", "templateId"],
    // 049: the own exercise shows the editor's tab strip, the template the read-only switcher.
    prepare: async (page, path, ids) => {
      if (path.endsWith(ids.exerciseId)) {
        await expect(page.locator("#tablature-tabs [role=tab]")).toHaveCount(2);
      } else {
        await expectSwitcher(page, "#template-tablature-switcher");
      }
    },
  },
  "/progress": { signedIn: true, open: async () => "/progress" },
  "/account/export": { signedIn: true, open: async () => "/account/export" },
  "/account/delete": { signedIn: true, open: async () => "/account/delete" },
  "/account/reminders": { signedIn: true, open: async () => "/account/reminders" },
  // 067: the screen of the account's sign-in methods (one Google method; the states with both and
  // with the form open are covered by sign-in-methods-layout.spec.ts).
  "/account/sign-in-methods": { signedIn: true, open: async () => "/account/sign-in-methods" },
  // 063: the confirmation of a personal link (the user's own, made by the test route) and, as the
  // second path, the one neutral page of a link that matches nothing.
  "/reminders/off/:token": {
    signedIn: true,
    open: async (page) => {
      const response = await page.request.get("/__test__/reminders/off-link");
      expect(response.status()).toBe(200);
      return ((await response.json()) as { path: string }).path;
    },
    also: () => ["/reminders/off/garbled"],
  },
  // 070: the plans page and the page after the payment company's page; the shop is open for the
  // visit (the switch is shared by the billing specs). The states that need a purchase (confirming,
  // confirmed, refused) are read by billing-layout.spec.ts.
  "/account/pro": {
    signedIn: true,
    open: async (page) => {
      await openSales(page);
      return "/account/pro";
    },
    also: () => ["/account/pro?plan=yearly&brazil=1&method=pix"],
  },
  "/account/pro/return": {
    signedIn: true,
    open: async (page) => {
      await openSales(page);
      return "/account/pro/return";
    },
    also: () => ["/account/pro/return?canceled=1"],
  },
  // 071: the Subscription screen, its return from the company's card page and one receipt, each
  // with a card payment made for the visit (states per account are read by billing-subscription-*).
  "/account/subscription": {
    signedIn: true,
    open: async (page) => {
      await subscribeByCard(page);
      return "/account/subscription";
    },
  },
  "/account/subscription/card/return": {
    signedIn: true,
    open: async (page) => {
      await subscribeByCard(page);
      return "/account/subscription/card/return?canceled=1";
    },
  },
  "/account/subscription/receipts/:id": {
    signedIn: true,
    open: async (page) => {
      await subscribeByCard(page);
      await page.goto("/account/subscription");
      const href = await page.locator("[id^='receipt-link-']").first().getAttribute("href");
      return href as string;
    },
  },
  // 070: the personal Pix reminder stop link of the account (made by the test route) and, as the
  // second path, the one neutral page of a link that matches nothing.
  "/pro/reminders/off/:token": {
    signedIn: true,
    open: async (page) => {
      const response = await page.request.get("/__test__/billing/pix-reminder-link");
      expect(response.status()).toBe(200);
      return ((await response.json()) as { path: string }).path;
    },
    also: () => ["/pro/reminders/off/garbled"],
  },
  "/gallery": { signedIn: true, open: async () => "/gallery", also: () => ["/gallery?source=community"] },
  "/plan/:id/publish": {
    signedIn: true,
    open: async (_page, ids) => `/plan/${ids.publishPlanId}/publish`,
    needs: ["publishPlanId"],
  },
  "/plan/:id/publish/update": {
    signedIn: true,
    open: async (_page, ids) => `/plan/${ids.publishedPlanId}/publish/update`,
    needs: ["publishedPlanId"],
  },
  "/gallery/publications/:id": {
    signedIn: true,
    open: async (_page, ids) => `/gallery/publications/${ids.publicationId}`,
    needs: ["publicationId"],
  },
  "/gallery/publications/:id/exercises/:ref": {
    signedIn: true,
    open: async (_page, ids) => `/gallery/publications/${ids.publicationId}/exercises/${ids.publicationRef}`,
    needs: ["publicationId", "publicationRef"],
    prepare: async (page) => expectSwitcher(page, "#template-tablature-switcher"),
  },
  "/gallery/plans/:key": { signedIn: true, open: async () => `/gallery/plans/${PLAN_KEY}` },
  "/gallery/plans/:key/exercises/:template_key": {
    signedIn: true,
    open: async (_page, ids) => `/gallery/plans/${PLAN_KEY}/exercises/${ids.templateKey}`,
    needs: ["templateKey"],
    prepare: async (page) => expectSwitcher(page, "#template-tablature-switcher"),
  },
  // 061: the Portuguese addresses of the two team-plan pages, the same screens always in Portuguese.
  "/pt-BR/gallery/plans/:key": { signedIn: true, open: async () => `/pt-BR/gallery/plans/${PLAN_KEY}` },
  "/pt-BR/gallery/plans/:key/exercises/:template_key": {
    signedIn: true,
    open: async (_page, ids) => `/pt-BR/gallery/plans/${PLAN_KEY}/exercises/${ids.templateKey}`,
    needs: ["templateKey"],
    prepare: async (page) => expectSwitcher(page, "#template-tablature-switcher"),
  },
};

const AUDIT_CHORD = {
  name: "Am",
  root: "A",
  variation: "m",
  starting_fret: 1,
  strings: [
    { state: "muted" },
    { state: "open" },
    { state: "fretted", row: 2, finger: 2 },
    { state: "fretted", row: 2, finger: 3 },
    { state: "fretted", row: 1, finger: 1 },
    { state: "open" },
  ],
  barre: null,
};

// The blocks carry the four built tools, so the /practice audit sees the recorder and Note Reader wells (044 T067, 101 T058).
const WEEK = [1, 2, 3].map((day) => ({
  day,
  count: 2,
  duration_minutes: 15,
  start_bpm: 60,
  target_bpm: 80,
  tools: ["metronome", "tuner", "recorder", "note_reader"],
  // 049: every exercise has two labeled tablatures, so the practice and the gallery exercise
  // routes are audited with the switcher.
  tablatures: POSITION_5_AND_LEGATO,
}));

/** The global fixtures the gallery and template visits need; call once before the visits. */
export async function loadVisitFixtures(request: APIRequestContext) {
  await deleteAllPlans(request);
  await loadStarterPlans(request);
  // A starter template the plan uses carries a clip, an audio item, two tablatures and a diagram, so
  // both changed routes (the gallery exercise and the library template view) are audited with material.
  await loadTemplates(request, [
    template("chromatic-1-2-3-4", "Cromático 1-2-3-4", {
      category: "warm_up",
      default_duration_minutes: 5,
      texts: {
        pt: { name: "Cromático 1-2-3-4", instructions: "Toque a sequência cromática 1-2-3-4 em cada corda." },
        en: { name: "Chromatic 1-2-3-4", instructions: "Play the 1-2-3-4 chromatic sequence on each string." },
      },
      clips: [clip()],
      audio_items: [audioItem()],
      tablatures: [variation("Position 5"), variation("Legato", { tempo_hint: 96 })],
      fretboard: diagram(),
      chords: [AUDIT_CHORD],
    }),
  ]);
}

const NO_IDS: Ids = {
  planId: "",
  exerciseId: "",
  templateKey: "",
  templateId: "",
  publishPlanId: "",
  publishedPlanId: "",
  publicationId: "",
  publicationRef: "",
  teamWithdrawnPlanId: "",
  teamChangedPlanId: "",
};

// One seeder per group of `Ids` fields; each returns only the fields it owns (research.md R-05).
type Seeder = { fields: (keyof Ids)[]; run: (page: Page, templateName: string) => Promise<Partial<Ids>> };

const SEEDERS: Seeder[] = [
  { fields: ["planId"], run: async (page) => ({ planId: await seedPlan(page, WEEK) }) },
  {
    // The own exercise carries a chord and two tablatures, so the editor and the tool wells are audited with material.
    fields: ["exerciseId"],
    run: async (page) => {
      await openNewExercise(page);
      await fillExercise(page, { name: "Audit exercise" });
      await addShape(page, "C", "maj");
      await addTablature(page, "blank");
      await saveExercise(page);
      return { exerciseId: page.url().split("/exercises/")[1].split("?")[0] };
    },
  },
  {
    fields: ["templateKey", "templateId"],
    run: async (page, templateName) => {
      await page.goto(`/gallery/plans/${PLAN_KEY}`);
      const link = page.locator("#gallery-exercises a[id$='-open']").first();
      const templateKey = ((await link.getAttribute("id")) ?? "").replace(/^gallery-exercise-|-open$/g, "");
      await page.goto("/exercises");
      await openTemplateView(page, templateName);
      return { templateKey, templateId: page.url().split("/exercises/")[1].split("?")[0] };
    },
  },
  // One plan stays unpublished for the publish page.
  {
    fields: ["publishPlanId"],
    run: async (page) => ({ publishPlanId: await seedPlan(page, WEEK, { name: "Publish audit" }) }),
  },
  // A second one is published for the community routes.
  {
    fields: ["publishedPlanId", "publicationId", "publicationRef"],
    run: async (page) => {
      const publishedPlanId = await seedPlan(page, WEEK, { name: "Published audit" });
      await publishPlan(page, publishedPlanId, { title: "Audit publication" });
      const href = (await page.locator("#plan-published-link").getAttribute("href")) ?? "";
      const publicationId = href.split("/gallery/publications/")[1];
      await page.goto(`/gallery/publications/${publicationId}`);
      const exerciseLink = page.locator("[id^='gallery-exercise-'][id$='-open']").first();
      const publicationRef = ((await exerciseLink.getAttribute("href")) ?? "").split("/exercises/")[1];
      return { publishedPlanId, publicationId, publicationRef };
    },
  },
  // 040: two publications the team withdrew; the second plan then gets a counted change, so the
  // Plan screen is audited with the notice before and after the publish action appears.
  {
    fields: ["teamWithdrawnPlanId", "teamChangedPlanId"],
    run: async (page) => {
      const token = await mintTeamToken(page.request, "Conformance audit");
      const teamWithdrawnPlanId = await seedPlan(page, WEEK, { name: "Team withdrawn audit" });
      await publishPlan(page, teamWithdrawnPlanId, { title: "Team withdrawn audit publication" });
      const teamChangedPlanId = await seedPlan(page, WEEK, { name: "Team changed audit" });
      await publishPlan(page, teamChangedPlanId, { title: "Team changed audit publication" });
      for (const id of [teamWithdrawnPlanId, teamChangedPlanId]) {
        await page.goto(`/plan/${id}`);
        const link = (await page.locator("#plan-published-link").getAttribute("href")) ?? "";
        await teamWithdraw(page.request, token, link.split("/gallery/publications/")[1]);
      }
      await editPlanBlock(page, teamChangedPlanId, 1);
      return { teamWithdrawnPlanId, teamChangedPlanId };
    },
  },
];

/** Seeds only the seeders that own a field of `needs`; the other ids stay empty strings. */
export async function seedVisitIdsFor(
  page: Page,
  needs: (keyof Ids)[] = [],
  templateName = "Cromático 1-2-3-4",
): Promise<Ids> {
  const ids: Ids = { ...NO_IDS };
  for (const seeder of SEEDERS) {
    if (!seeder.fields.some((field) => needs.includes(field))) continue;
    Object.assign(ids, await seeder.run(page, templateName));
  }
  return ids;
}

/** Seeds the signed-in user's plan, exercise and the template ids the visits open. */
export function seedVisitIds(page: Page, templateName = "Cromático 1-2-3-4"): Promise<Ids> {
  return seedVisitIdsFor(page, Object.keys(NO_IDS) as (keyof Ids)[], templateName);
}
