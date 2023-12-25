import { allure } from "allure-playwright";
import { test } from '@playwright/test';

test.afterEach(async ({ page }) => {
  await allure.attachment("screenshot", await page.screenshot(), {
    contentType: "image/png"
  });
});
