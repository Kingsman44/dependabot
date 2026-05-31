import { defineConfig, devices } from "@playwright/test";

const setupEnv = process.env.SETUP_E2E_ENVIRONMENT === "true";
const setup = [
  {
    name: "setup",
    testMatch: "global-setup.ts",
    teardown: "teardown"
  },
  {
    name: "teardown",
    testMatch: "global-teardown.ts"
  }
];
const resetMocks = {
  name: "reset-mocks",
  testMatch: "mock-reset.ts",
  dependencies: setupEnv ? ["setup"] : []
};
const projects = [
  {
    name: "api",
    testMatch: "api/**/*.spec.ts",
    dependencies: setupEnv ? ["setup", "reset-mocks"] : ["reset-mocks"]
  },
  {
    name: "ui",
    testMatch: "ui/**/*.spec.ts",
    dependencies: setupEnv ? ["setup", "reset-mocks"] : ["reset-mocks"]
  }
];

/**
 * See https://playwright.dev/docs/test-configuration.
 */
export default defineConfig({
  testDir: "./spec/e2e/tests",
  outputDir: "./tmp/test-results",
  /* Fail the build on CI if you accidentally left test.only in the source code. */
  forbidOnly: Boolean(process.env.CI),
  /* Retry tests once before failing */
  retries: process.env.CI ? 1 : 0,
  /* Run tests in parallel on CI */
  workers: process.env.CI ? 2 : 1,
  /* Reporter to use. See https://playwright.dev/docs/test-reporters */
  reporter: [
    ["list"],
    ["junit", { outputFile: "tmp/playwright.xml" }],
    ["allure-playwright", { resultsDir: "tmp/allure-results", detail: false }]
  ],
  /* Shared settings for all the projects below. See https://playwright.dev/docs/api/class-testoptions. */
  use: {
    /* Set headless browser option */
    headless: process.env.HEADLESS !== "false",
    /* Base URL to use in actions like `await page.goto('/')`. */
    baseURL: process.env.APP_URL || "http://localhost:3000",
    /* Save screenshot on failure */
    screenshot: "only-on-failure",
    ...devices["Desktop Chrome"]
  },
  /* Configure projects to run */
  projects: setupEnv ? [...setup, resetMocks, ...projects] : [resetMocks, ...projects]
});
