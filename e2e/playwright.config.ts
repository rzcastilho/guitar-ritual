import { readdirSync } from "node:fs";
import { defineConfig, devices } from "@playwright/test";

// Tests run against a production-mode build served over HTTPS on localhost (plan.md R-17).
const baseURL = "https://localhost:4443";

// These specs reset and reload the shared plans (and the starter templates every user sees), so each
// file is its own project, chained one after the other (the first is `gallery`); files within one
// project would otherwise run in parallel, against each other and against the `chromium` specs.
const galleryFiles = readdirSync("./tests")
  .filter((f) => /^(gallery|moderation|publication|publish)-.*\.spec\.ts$/.test(f))
  .sort();
const galleryProjects = galleryFiles.map((file, i) => ({
  name: i === 0 ? "gallery" : `gallery:${file.replace(/^gallery-|\.spec\.ts$/g, "")}`,
  testMatch: file,
  dependencies: [i === 0 ? "templates" : i === 1 ? "gallery" : `gallery:${galleryFiles[i - 1].replace(/^gallery-|\.spec\.ts$/g, "")}`],
  use: { ...devices["Desktop Chrome"] },
}));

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
  // Templates are visible to every user, so the specs that load them (and the gallery ones) run after the rest, which
  // expect an empty template library (globalSetup clears it before the run).
  projects: [
    {
      name: "chromium",
      testIgnore: [/(templates|gallery|moderation|publication|publish)-.*\.spec\.ts/, /i18n-content\.spec\.ts/, /i18n-pseudo-layout\.spec\.ts/, /system-states-load\.spec\.ts/, /audit-045-layout\.spec\.ts/, /practice-metronome-timing\.spec\.ts/],
      use: { ...devices["Desktop Chrome"] },
    },
    {
      name: "templates",
      testMatch: /(templates-.*|i18n-content)\.spec\.ts/,
      dependencies: ["chromium"],
      use: { ...devices["Desktop Chrome"] },
    },
    ...galleryProjects,
    {
      // The pseudo-language audit loads the global starter plans, so it follows the gallery chain.
      name: "i18n-pseudo",
      testMatch: /i18n-pseudo-layout\.spec\.ts/,
      dependencies: [galleryProjects[galleryProjects.length - 1].name],
      use: { ...devices["Desktop Chrome"] },
    },
    {
      // The 045 layout audit loads the global starter plans and arms global load faults, so it runs
      // alone after the chain, like the pseudo-language audit.
      name: "audit-045",
      testMatch: /audit-045-layout\.spec\.ts/,
      dependencies: ["i18n-pseudo"],
      fullyParallel: false,
      workers: 1,
      use: { ...devices["Desktop Chrome"] },
    },
    {
      // The load fault seams are global to the server: any other list load would consume the armed
      // fault, so these specs run alone, after everything else.
      name: "load-faults",
      testMatch: /system-states-load\.spec\.ts/,
      dependencies: ["chromium", "templates", "i18n-pseudo", "audit-045", ...galleryProjects.map(project => project.name)],
      fullyParallel: false,
      workers: 1,
      use: { ...devices["Desktop Chrome"] },
    },
    {
      // The @timing specs measure frame and audio-clock latency on the real clock: they run last
      // and alone, so the other workers do not load the host while they measure.
      name: "timing",
      testMatch: /practice-metronome-timing\.spec\.ts/,
      dependencies: ["load-faults"],
      fullyParallel: false,
      workers: 1,
      use: { ...devices["Desktop Chrome"] },
    },
  ],
  webServer: {
    command: "../scripts/e2e/start_prod.sh",
    url: `${baseURL}/health`,
    ignoreHTTPSErrors: true,
    reuseExistingServer: !process.env.CI,
    // The command builds the release first; without a cached build (CI) that takes several minutes.
    timeout: 900_000,
  },
});
