import { allure } from "allure-playwright";

const afterEach = async ({ page }) => {
  await allure.attachment("screenshot", await page.screenshot(), {
    contentType: "image/png"
  });
};

export default afterEach;
