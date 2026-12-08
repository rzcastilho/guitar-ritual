import { defineConfig, devices } from "@playwright/test";

// Tests run against a production-mode build served over HTTPS on localhost (plan.md R-17).
const baseURL = "https://localhost:4443";

export default defineConfig({
  testDir: "./tests",
  outputDir: "./results",
  fullyParallel: true,
  reporter: [["list"]],
  use: {
    baseURL,
    ignoreHTTPSErrors: true,
    launchOptions: { args: ["--ignore-certificate-errors"] },
  },
  globalSetup: "./support/reset-templates.ts",
  // Templates are visible to every user, so the specs that load them run after the rest, which
  // expect an empty template library (globalSetup clears it before the run).
  projects: [
    { name: "chromium", testIgnore: /templates-.*\.spec\.ts/, use: { ...devices["Desktop Chrome"] } },
    {
      name: "templates",
      testMatch: /templates-.*\.spec\.ts/,
      dependencies: ["chromium"],
      use: { ...devices["Desktop Chrome"] },
    },
  ],
  webServer: {
    command: "../scripts/e2e/start_prod.sh",
    url: `${baseURL}/health`,
    ignoreHTTPSErrors: true,
    reuseExistingServer: !process.env.CI,
    timeout: 120_000,
  },
});
