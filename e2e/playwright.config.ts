import { readFileSync } from "node:fs";
import { defineConfig, devices } from "@playwright/test";

// Tests run against a production-mode build served over HTTPS on localhost (plan.md R-17).
const baseURL = `https://localhost:${process.env.E2E_HTTPS_PORT ?? "4443"}`;

// `groups.json` is the only list of browser groups (one CI job each) and of the projects in each.
// With `E2E_GROUP` set (scripts/check.sh browser <group>, CI) the projects have no cross-group
// dependencies, so `--project` of one group runs exactly that group. With it unset (plain
// `npm --prefix e2e test`) every project of group n depends on all projects of group n - 1, so one
// invocation against one server still runs the whole suite in order (research.md R-04).
type Group = { name: string; projects: string[]; workers?: number };
const groups: Group[] = JSON.parse(readFileSync("./groups.json", "utf8")).groups;
const splitGroup = process.env.E2E_GROUP;
if (splitGroup && !groups.some((group) => group.name === splitGroup)) {
  throw new Error(`E2E_GROUP names no group in groups.json: ${splitGroup}`);
}

// Gallery specs that only read: they never reset, load, publish, withdraw or report anything, nor arm
// a fault, so they share one parallel project (research.md R-02). Unclear means writes (C-13).
export const GALLERY_READ_ONLY = ["gallery-entry", "publish-a11y", "publish-empty-plan"];

const specFile = (names: string[]) => new RegExp(`/(${names.join("|")})\\.spec\\.ts$`);
const readOnlySpecs = specFile(GALLERY_READ_ONLY);
const conformanceAuditSpec = specFile(["gallery-conformance-audit"]);
const templatesSpecs = /\/(templates-.*|i18n-content)\.spec\.ts$/;
const gallerySpecs = /\/gallery-.*\.spec\.ts$/;
const communitySpecs = /\/(moderation|publication|publish)-.*\.spec\.ts$/;
const i18nPseudoSpec = specFile(["i18n-pseudo-layout"]);
const audit045Spec = specFile(["audit-045-layout"]);
const loadFaultsSpec = specFile(["system-states-load"]);
const timingSpec = specFile(["practice-metronome-timing"]);
const serverClockSpec = specFile(["account-reminders-email", "account-reminders-off"]);

// The catch-all is split by feature area into groups of at most ~400 tests and ~8 minutes of
// single-worker test time (constitution, Development Workflow). Patterns anchor on the file name:
// `/clips-` does not match `practice-clips-*`, `/audio-` does not match `audit-*`.
const a11ySpec = specFile(["a11y"]);
const signInSpecs = /\/sign-in-methods-.*\.spec\.ts$/;
const accountSpecs =
  /\/(sign-in.*|google-sign-in|account-.*|restricted|session-expiry|data-export|landing.*|logo-animation|i18n-detection|i18n-switch|not-found|health|brand|fonts|theme.*)\.spec\.ts$/;
const practiceToolsSpecs = /\/practice-(tuner|metronome|recorder|note-reader)(-.*)?\.spec\.ts$/;
const practiceSpecs = /\/practice-.*\.spec\.ts$/;
const exercisesSpecs = /\/(exercises|tablature)-.*\.spec\.ts$/;
const diagramsSpecs = /\/(fretboard|chords)-.*\.spec\.ts$/;
const mediaSpecs = /\/(clips-.*|clip-player-real|audio-.*)\.spec\.ts$/;
const plansSpecs = /\/(plan-.*|plans-.*|progress.*)\.spec\.ts$/;
const billingSpecs = /\/billing-.*\.spec\.ts$/;
const billingSalesClosedSpec = specFile(["billing-sales-closed", "billing-launch"]);
// `billing-failures` also switches the company down for a moment, so it takes its turn here too.
const billingProviderDownSpec = specFile(["billing-subscription-provider-down", "billing-failures"]);

const desktop = { ...devices["Desktop Chrome"] };

// `shell` takes every spec the other projects do not select, so a new file lands there unless its
// name starts with a prefix some other project owns.
const otherSpecs = [
  a11ySpec,
  accountSpecs,
  signInSpecs,
  practiceSpecs,
  exercisesSpecs,
  diagramsSpecs,
  mediaSpecs,
  plansSpecs,
  billingSpecs,
  templatesSpecs,
  gallerySpecs,
  communitySpecs,
  i18nPseudoSpec,
  audit045Spec,
  loadFaultsSpec,
  timingSpec,
];

const projects = [
  { name: "a11y", testMatch: a11ySpec, use: desktop },
  // `accountSpecs` also matches `sign-in-methods-*` (its `sign-in.*`); those run apart in `sign-in`.
  // The reminder specs that set the server clock stay in `server-clock`.
  { name: "account", testMatch: accountSpecs, testIgnore: [signInSpecs, serverClockSpec], use: desktop },
  {
    // `age-proofs` and `fail-notices` change state every browser shares (every pending proof, the
    // capture mailbox), so these specs run one after the other on one worker.
    name: "sign-in",
    testMatch: signInSpecs,
    fullyParallel: false,
    workers: 1,
    use: desktop,
  },
  // `practice-metronome-timing` stays in `timing`; the tool specs run apart in `practice-tools`.
  { name: "practice", testMatch: practiceSpecs, testIgnore: [timingSpec, practiceToolsSpecs], use: desktop },
  { name: "practice-tools", testMatch: practiceToolsSpecs, testIgnore: timingSpec, use: desktop },
  { name: "exercises", testMatch: exercisesSpecs, use: desktop },
  { name: "diagrams", testMatch: diagramsSpecs, use: desktop },
  { name: "media", testMatch: mediaSpecs, use: desktop },
  { name: "plans", testMatch: plansSpecs, use: desktop },
  {
    // Closes the shop that every other billing spec keeps open, so it runs alone on one worker and
    // first (`billing` depends on it); each billing spec opens the shop again in its own setup.
    name: "billing-sales-closed",
    testMatch: billingSalesClosedSpec,
    fullyParallel: false,
    workers: 1,
    use: desktop,
  },
  {
    // Switches the simulated payment company down (and slow) for seconds at a time, and that switch
    // is global to the server: every other billing spec would fail to start a payment meanwhile. So
    // it runs alone on one worker, after `billing-sales-closed` and before `billing`.
    name: "billing-provider-down",
    testMatch: billingProviderDownSpec,
    fullyParallel: false,
    workers: 1,
    use: desktop,
  },
  {
    name: "billing",
    testMatch: billingSpecs,
    testIgnore: [billingSalesClosedSpec, billingProviderDownSpec],
    use: desktop,
  },
  {
    name: "shell",
    testIgnore: otherSpecs,
    use: desktop,
  },
  {
    // The templates are visible to every user, so the specs that load them run apart from the rest,
    // which expect an empty template library (globalSetup clears it before the run).
    name: "templates",
    testMatch: templatesSpecs,
    use: desktop,
  },
  {
    name: "gallery-read",
    testMatch: readOnlySpecs,
    fullyParallel: true,
    use: desktop,
  },
  {
    // These specs reset and reload the shared plans (and the starter templates every user sees), so
    // they run one file after the other on one worker.
    name: "gallery-write",
    testMatch: gallerySpecs,
    testIgnore: [conformanceAuditSpec, readOnlySpecs],
    fullyParallel: false,
    workers: 1,
    use: desktop,
  },
  {
    // Publications, moderation and reports are shared state too: same rule as `gallery-write`.
    name: "community-write",
    testMatch: communitySpecs,
    testIgnore: readOnlySpecs,
    fullyParallel: false,
    workers: 1,
    use: desktop,
  },
  {
    name: "conformance-audit",
    testMatch: conformanceAuditSpec,
    use: desktop,
  },
  {
    // The pseudo-language audit loads the global starter plans.
    name: "i18n-pseudo",
    testMatch: i18nPseudoSpec,
    use: desktop,
  },
  {
    // The 045 layout audit loads the global starter plans and arms load faults, so it runs alone.
    name: "audit-045",
    testMatch: audit045Spec,
    fullyParallel: false,
    workers: 1,
    use: desktop,
  },
  {
    // A load fault armed with a session is keyed by user id, so other tests would not consume it
    // (research.md R-01); these specs still run alone on one worker, the cautious choice that the
    // `quiet` group needs (FR-002).
    name: "load-faults",
    testMatch: loadFaultsSpec,
    fullyParallel: false,
    workers: 1,
    use: desktop,
  },
  {
    // These specs set the one clock of the server to a past day. An account that signs in meanwhile
    // gets a session of that day, which has expired once the real time is back, so they run one
    // after the other while no other test signs in.
    name: "server-clock",
    testMatch: serverClockSpec,
    fullyParallel: false,
    workers: 1,
    use: desktop,
  },
  {
    // The @timing specs measure frame and audio-clock latency on the real clock: they run alone on
    // one worker, in a group with no other test, so nothing else loads the host while they measure.
    name: "timing",
    testMatch: timingSpec,
    fullyParallel: false,
    workers: 1,
    use: desktop,
  },
];

// Every project belongs to exactly one group, and every group entry names a project.
const projectNames = projects.map((project) => project.name);
for (const group of groups) {
  for (const name of group.projects) {
    if (!projectNames.includes(name)) throw new Error(`group entry matches no project: ${group.name} → ${name}`);
  }
}
for (const name of projectNames) {
  const owners = groups.filter((group) => group.projects.includes(name)).map((group) => group.name);
  if (owners.length === 0) throw new Error(`project in no group: ${name}`);
  if (owners.length > 1) throw new Error(`project in more than one group: ${name} (${owners.join(", ")})`);
}

const dependenciesOf = (name: string): string[] => {
  if (splitGroup) return [];
  const index = groups.findIndex((group) => group.projects.includes(name));
  return index === 0 ? [] : groups[index - 1].projects;
};

// Inside the billing group the two specs that change what every billing spec shares run first, one
// after the other: the closed shop, then the company's down switch.
const billingDependencies = (name: string): string[] =>
  name === "billing-provider-down" ? ["billing-sales-closed"] : name === "billing" ? ["billing-provider-down"] : [];

export default defineConfig({
  testDir: "./tests",
  outputDir: "./results",
  fullyParallel: true,
  // On GitHub a test that fails and then passes counts as flaky, not failed, so one timing failure
  // does not stop every project after it. The summary reporter names each flaky test.
  retries: process.env.CI ? 2 : 0,
  reporter: [
    ["list"],
    ["./support/project-summary-reporter.ts"],
    // Marks each failure on the run's page in GitHub Actions.
    ...(process.env.GITHUB_ACTIONS ? [["github"] as const] : []),
  ],
  use: {
    baseURL,
    ignoreHTTPSErrors: true,
    locale: "pt-BR",
    launchOptions: { args: ["--ignore-certificate-errors"] },
    // Every browser has already seen the landing page's first-visit intro (026), so landing specs
    // start on the finished hero; logo-animation.spec.ts clears this for its own tests.
    storageState: {
      cookies: [],
      origins: [{ origin: baseURL, localStorage: [{ name: "fretmonk:landing-intro-seen", value: "1" }] }],
    },
  },
  globalSetup: "./support/reset-templates.ts",
  projects: projects.map((project) => ({
    ...project,
    dependencies: [...dependenciesOf(project.name), ...billingDependencies(project.name)],
  })),
  webServer: {
    command: "../scripts/e2e/start_prod.sh",
    url: `${baseURL}/health`,
    ignoreHTTPSErrors: true,
    reuseExistingServer: !process.env.CI,
    // The command builds the release first; without a cached build (CI) that takes several minutes.
    timeout: 900_000,
  },
});
