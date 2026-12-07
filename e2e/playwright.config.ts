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
  projects: [{ name: "chromium", use: { ...devices["Desktop Chrome"] } }],
  webServer: {
    command: "../scripts/e2e/start_prod.sh",
    url: `${baseURL}/health`,
    ignoreHTTPSErrors: true,
    reuseExistingServer: !process.env.CI,
    timeout: 120_000,
  },
});
