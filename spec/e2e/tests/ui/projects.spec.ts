import { test, expect } from "@playwright/test";

test("renders main page", async ({ page }) => {
  await page.goto("/");

  await expect(page).toHaveTitle(/Dependabot Gitlab/);
});
