import { defineConfig, devices } from "@playwright/test";
import { env } from "process";

const ci = env.CI == "true";
const setupEnv = env.SETUP_E2E_ENVIRONMENT == "true";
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
    dependencies: setupEnv ? ["setup"] : ["reset-mocks"]
  },
  {
    name: "ui",
    testMatch: "ui/**/*.spec.ts",
    dependencies: setupEnv ? ["setup"] : ["reset-mocks"]
  }
];

/**
 * See https://playwright.dev/docs/test-configuration.
 */
export default defineConfig({
  testDir: "./spec/e2e/tests",
  outputDir: "./tmp/test-results",
  /* Fail the build on CI if you accidentally left test.only in the source code. */
  forbidOnly: ci,
  /* Retry tests once before failing */
  retries: 1,
  /* Run tests in parallel on CI */
  workers: ci ? 2 : 1,
  /* Reporter to use. See https://playwright.dev/docs/test-reporters */
  reporter: [
    ["list"],
    ["junit", { outputFile: "tmp/playwright.xml" }],
    ["allure-playwright", { resultsDir: "tmp/allure-results", detail: false }]
  ],
  /* Shared settings for all the projects below. See https://playwright.dev/docs/api/class-testoptions. */
  use: {
    /* Set headless browser option */
    headless: env.HEADLESS !== "false",
    /* Base URL to use in actions like `await page.goto('/')`. */
    baseURL: env.APP_URL || "http://localhost:3000",
    /* Save screenshot on failure */
    screenshot: "only-on-failure",
    ...devices["Desktop Chrome"]
  },
  /* Configure projects to run */
  projects: setupEnv ? [...setup, resetMocks, ...projects] : [resetMocks, ...projects]
});
