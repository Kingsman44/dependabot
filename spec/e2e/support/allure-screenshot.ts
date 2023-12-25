import { Page } from "@playwright/test";
import { allure } from "allure-playwright";

export const saveScreenshot = async (page: Page) => {
  await allure.attachment("screenshot", await page.screenshot(), {
    contentType: "image/png"
  });
};
