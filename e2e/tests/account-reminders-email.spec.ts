import { test, expect, type APIRequestContext, type Page } from "@playwright/test";
import { signIn } from "../support/auth";
import { seedPlan } from "../support/plans";
import { TUESDAY, TUESDAY_NOON, openPractice, sessionsOn } from "../support/practice";

// 063 practice reminders: the email a due reminder produces, through the fake mailbox and the
// clock and dispatch seams of the e2e build (US1), and the days that send nothing (US2).

// 2026-12-29 is a Tuesday; 19:00 in America/Sao_Paulo (UTC-3) is 22:00 UTC.
const SAVED_AT = "2026-12-29T10:00:00Z";
const DUE_PLUS_5 = "2026-12-29T22:05:00Z";

// The days whose blocks are completed in the practice screen use the practice specs' Tuesday,
// which the server accepts as a fact date; the same 19:00 America/Sao_Paulo reminder.
const PRACTICE_SAVED_AT = `${TUESDAY}T10:00:00Z`;
const PRACTICE_DUE_PLUS_5 = `${TUESDAY}T22:05:00Z`;

type Email = { to: string[]; subject: string; text: string; html: string; headers: Record<string, string>; message_id: string };

test.use({ timezoneId: "America/Sao_Paulo" });

// The server clock is one global value: the tests of this file take turns with it.
test.describe.configure({ mode: "serial" });

test.afterEach(async ({ request }) => {
  await setClock(request, null);
  await mailbox(request, "recover");
});

function persona() {
  const id = `${Date.now()}-${Math.random().toString(36).slice(2, 8)}`;
  return { sub: `reminders-mail-${id}`, email: `reminders-mail-${id}@example.com`, name: "Mail Tester" };
}

async function setClock(request: APIRequestContext, now: string | null) {
  const response = await request.post("/__test__/reminders/clock", { data: { now } });
  expect(response.status()).toBe(204);
}

async function mailbox(request: APIRequestContext, action: "fail" | "recover") {
  const response = await request.post(`/__test__/reminders/mailbox/${action}`);
  expect(response.status()).toBe(204);
}

async function dispatch(request: APIRequestContext) {
  const response = await request.post("/__test__/reminders/dispatch");
  expect(response.status()).toBe(200);
}

async function mailboxFor(request: APIRequestContext, address: string): Promise<Email[]> {
  const response = await request.get("/__test__/reminders/mailbox");
  expect(response.status()).toBe(200);
  const { emails } = (await response.json()) as { emails: Email[] };
  return emails.filter((email) => email.to.includes(address));
}

/** Saves "on at 19:00" on the Reminders screen, with the clock at `SAVED_AT`. */
async function turnOn(page: Page, request: APIRequestContext, savedAt = SAVED_AT) {
  await setClock(request, savedAt);
  await page.goto("/account/reminders");
  await expect(page.locator(".phx-connected").first()).toBeVisible();
  await page.locator("#reminders-enabled-on").click();
  await page.locator("#reminders-save").click();
  await expect(page.locator("#reminders-status")).not.toBeEmpty();
}

test.describe("English account", () => {
  test.use({ locale: "en-US" });

  test("US1: a due reminder reaches the mailbox with the plan, blocks, minutes and the practice button", async ({ page, request }) => {
    const me = persona();
    await signIn(page, me);
    await seedPlan(page, [{ day: 2, count: 3, duration_minutes: 15 }], { name: "Morning routine", active: true });

    await turnOn(page, request);
    await setClock(request, DUE_PLUS_5);
    await dispatch(request);

    const emails = await mailboxFor(request, me.email);
    expect(emails).toHaveLength(1);
    const [email] = emails;
    expect(email.subject).toBe("Your practice for today");
    expect(email.text).toContain("Morning routine");
    expect(email.text).toContain("3 blocks");
    expect(email.text).toContain("45 min");
    expect(email.html).toContain(">Open today&#39;s practice<");
    expect(email.html).toMatch(/href="[^"]*\/practice"/);
    expect(email.headers["List-Unsubscribe"]).toContain("/reminders/off/");
    expect(email.headers["List-Unsubscribe-Post"]).toBe("List-Unsubscribe=One-Click");

    // A second dispatch the same day sends nothing more
    await dispatch(request);
    expect(await mailboxFor(request, me.email)).toHaveLength(1);
  });

  test("US1: nothing is sent right after saving, before the due time", async ({ page, request }) => {
    const me = persona();
    await signIn(page, me);
    await seedPlan(page, [{ day: 2, count: 1, duration_minutes: 10 }], { active: true });

    await turnOn(page, request);
    await dispatch(request);

    expect(await mailboxFor(request, me.email)).toHaveLength(0);
  });

  test("US1-4: the button leads a signed-out visitor through sign-in to the practice", async ({ page, request, browser }) => {
    const me = persona();
    await signIn(page, me);
    await seedPlan(page, [{ day: 2, count: 2, duration_minutes: 10 }], { active: true });
    await turnOn(page, request);
    await setClock(request, DUE_PLUS_5);
    await dispatch(request);

    const [email] = await mailboxFor(request, me.email);
    const href = email.html.match(/href="([^"]*\/practice)"/)![1];

    const visitor = await browser.newContext({ locale: "en-US", ignoreHTTPSErrors: true });
    const visitorPage = await visitor.newPage();
    await visitorPage.goto(new URL(href).pathname);
    await expect(visitorPage).toHaveURL(/\/sign-in/);
    await signIn(visitorPage, me, /\/practice$/, new URL(href).pathname);
    await visitor.close();
  });
});

test.describe("English account: nothing to remind (US2)", () => {
  test.use({ locale: "en-US" });

  test("US2-1: a rest day sends nothing", async ({ page, request }) => {
    const me = persona();
    await signIn(page, me);
    // The plan practices on Monday; the reminder day is a Tuesday
    await seedPlan(page, [{ day: 1, count: 2, duration_minutes: 10 }], { active: true });

    await turnOn(page, request);
    await setClock(request, DUE_PLUS_5);
    await dispatch(request);

    expect(await mailboxFor(request, me.email)).toHaveLength(0);
  });

  test("US2-2: no active plan sends nothing", async ({ page, request }) => {
    const me = persona();
    await signIn(page, me);
    await seedPlan(page, [{ day: 2, count: 2, duration_minutes: 10 }], { active: false });

    await turnOn(page, request);
    await setClock(request, DUE_PLUS_5);
    await dispatch(request);

    expect(await mailboxFor(request, me.email)).toHaveLength(0);
  });

  test("US2-3: a day with every block completed sends nothing", async ({ page, request }) => {
    const me = persona();
    await signIn(page, me);
    await seedPlan(page, [{ day: 2, count: 2, duration_minutes: 10 }], { active: true });

    await turnOn(page, request, PRACTICE_SAVED_AT);
    await page.clock.install({ time: TUESDAY_NOON });
    await openPractice(page);
    await page.locator("#practice-complete").click();
    await page.locator("#practice-complete").click();
    await expect.poll(async () => (await sessionsOn(page, TUESDAY)).length).toBe(1);

    await setClock(request, PRACTICE_DUE_PLUS_5);
    await dispatch(request);

    expect(await mailboxFor(request, me.email)).toHaveLength(0);
  });

  test("US2-4: a partly completed day still sends, with the totals of the whole day", async ({ page, request }) => {
    const me = persona();
    await signIn(page, me);
    await seedPlan(page, [{ day: 2, count: 2, duration_minutes: 10 }], { active: true });

    await turnOn(page, request, PRACTICE_SAVED_AT);
    await page.clock.install({ time: TUESDAY_NOON });
    await openPractice(page);
    const saved = page.waitForResponse((r) => r.url().endsWith("/practice/facts") && r.request().postData()?.includes("block_completed") === true);
    await page.locator("#practice-complete").click();
    await saved;

    await setClock(request, PRACTICE_DUE_PLUS_5);
    await dispatch(request);

    const emails = await mailboxFor(request, me.email);
    expect(emails).toHaveLength(1);
    expect(emails[0].text).toContain("2 blocks");
    expect(emails[0].text).toContain("20 min");
  });
});

test.describe("English account: an address that rejects mail (US5)", () => {
  test.use({ locale: "en-US" });

  // Tuesday to Friday, 19:00 in America/Sao_Paulo is 22:00 UTC; each day is dispatched in turn.
  const DAYS = ["2026-12-29", "2026-12-30", "2026-12-31", "2027-01-01"];

  async function dispatchOn(request: APIRequestContext, date: string) {
    await setClock(request, `${date}T22:05:00Z`);
    await dispatch(request);
  }

  async function reject(request: APIRequestContext, email: string) {
    const response = await request.post("/__test__/reminders/mailbox/reject", { data: { email } });
    expect(response.status()).toBe(204);
  }

  async function report(request: APIRequestContext, recordType: string, messageId: string, type?: string) {
    const response = await request.post("/__test__/reminders/report", {
      data: { record_type: recordType, type, message_id: messageId },
    });
    expect(response.status()).toBe(204);
  }

  test("US5-1: three refused reminders in a row stop the reminders and the screen explains why", async ({ page, request }) => {
    const me = persona();
    await signIn(page, me);
    await seedPlan(page, [2, 3, 4].map((day) => ({ day, count: 1, duration_minutes: 10 })), { active: true });
    await turnOn(page, request);
    await reject(request, me.email);

    for (const date of DAYS.slice(0, 3)) await dispatchOn(request, date);

    expect(await mailboxFor(request, me.email)).toHaveLength(0);
    await page.goto("/account/reminders");
    await expect(page.locator("#reminders[data-state='stopped']")).toBeVisible();
    await expect(page.locator("#reminders-stopped")).toBeVisible();
    await expect(page.locator("#reminders-enabled-off")).toHaveAttribute("aria-pressed", "true");
  });

  test("US5-2: a delivery report resets the count, so the next refusal does not stop the reminders", async ({ page, request }) => {
    const me = persona();
    await signIn(page, me);
    await seedPlan(page, [2, 3, 4, 5].map((day) => ({ day, count: 1, duration_minutes: 10 })), { active: true });
    await turnOn(page, request);

    await dispatchOn(request, DAYS[0]);
    const [delivered] = await mailboxFor(request, me.email);
    expect(delivered.message_id).toBeTruthy();

    await reject(request, me.email);
    await dispatchOn(request, DAYS[1]);
    await dispatchOn(request, DAYS[2]);

    await report(request, "Delivery", delivered.message_id);
    await dispatchOn(request, DAYS[3]);

    await page.goto("/account/reminders");
    await expect(page.locator("#reminders[data-state='on']")).toBeVisible();
    await expect(page.locator("#reminders-stopped")).toHaveCount(0);
  });

  test("US5-3: hard-bounce reports of three reminders stop the reminders", async ({ page, request }) => {
    const me = persona();
    await signIn(page, me);
    await seedPlan(page, [2, 3, 4].map((day) => ({ day, count: 1, duration_minutes: 10 })), { active: true });
    await turnOn(page, request);

    for (const date of DAYS.slice(0, 3)) await dispatchOn(request, date);
    const delivered = await mailboxFor(request, me.email);
    expect(delivered).toHaveLength(3);

    // A repeated report of one message counts once; a temporary kind counts never
    await report(request, "Bounce", delivered[0].message_id, "HardBounce");
    await report(request, "Bounce", delivered[0].message_id, "HardBounce");
    await report(request, "Bounce", delivered[1].message_id, "Transient");
    await page.goto("/account/reminders");
    await expect(page.locator("#reminders-stopped")).toHaveCount(0);

    await report(request, "Bounce", delivered[1].message_id, "BadEmailAddress");
    await report(request, "SpamComplaint", delivered[2].message_id);
    await page.reload();
    await expect(page.locator("#reminders-stopped")).toBeVisible();
  });
});

test.describe("English account: failures and lateness (US6)", () => {
  test.use({ locale: "en-US" });

  test("US6-1: a mailbox that recovers within two hours sends the reminder once", async ({ page, request }) => {
    const me = persona();
    await signIn(page, me);
    await seedPlan(page, [{ day: 2, count: 2, duration_minutes: 10 }], { active: true });
    await turnOn(page, request);

    await mailbox(request, "fail");
    await setClock(request, DUE_PLUS_5);
    await dispatch(request);
    expect(await mailboxFor(request, me.email)).toHaveLength(0);

    await mailbox(request, "recover");
    await setClock(request, "2026-12-29T23:30:00Z");
    await dispatch(request);
    expect(await mailboxFor(request, me.email)).toHaveLength(1);

    await dispatch(request);
    expect(await mailboxFor(request, me.email)).toHaveLength(1);
  });

  test("US6-2: a failure past two hours drops the reminder, and the next day is normal", async ({ page, request }) => {
    const me = persona();
    await signIn(page, me);
    await seedPlan(page, [2, 3].map((day) => ({ day, count: 2, duration_minutes: 10 })), { active: true });
    await turnOn(page, request);

    await mailbox(request, "fail");
    await setClock(request, DUE_PLUS_5);
    await dispatch(request);

    // The retry runs after the two hours: the mailbox is back, and the reminder is still not sent
    await mailbox(request, "recover");
    await setClock(request, "2026-12-30T00:30:00Z");
    await dispatch(request);
    expect(await mailboxFor(request, me.email)).toHaveLength(0);

    await setClock(request, "2026-12-30T22:05:00Z");
    await dispatch(request);
    const emails = await mailboxFor(request, me.email);
    expect(emails).toHaveLength(1);
    expect(emails[0].text).toContain("2 blocks");
  });

  test("US6-3: the practice page works while the mailbox fails", async ({ page, request }) => {
    const me = persona();
    await signIn(page, me);
    await seedPlan(page, [{ day: 2, count: 2, duration_minutes: 10 }], { active: true });
    await turnOn(page, request, PRACTICE_SAVED_AT);
    await mailbox(request, "fail");

    await setClock(request, PRACTICE_DUE_PLUS_5);
    await dispatch(request);
    expect(await mailboxFor(request, me.email)).toHaveLength(0);

    await page.clock.install({ time: TUESDAY_NOON });
    await openPractice(page);
    const saved = page.waitForResponse((r) => r.url().endsWith("/practice/facts") && r.request().postData()?.includes("block_completed") === true);
    await page.locator("#practice-complete").click();
    await saved;
  });
});

test.describe("Portuguese account", () => {
  test.use({ locale: "pt-BR" });

  test("US1: the email is in the language of the account", async ({ page, request }) => {
    const me = persona();
    await signIn(page, me);
    await seedPlan(page, [{ day: 2, count: 3, duration_minutes: 15 }], { name: "Rotina", active: true });

    await turnOn(page, request);
    await setClock(request, DUE_PLUS_5);
    await dispatch(request);

    const [email] = await mailboxFor(request, me.email);
    expect(email.subject).toBe("Sua prática de hoje");
    expect(email.text).toContain("3 blocos");
    expect(email.text).toContain("45 min");
  });
});
