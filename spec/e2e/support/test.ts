import { test as base } from "@playwright/test";
import { label } from "allure-js-commons";

export const test = base.extend<{ allureLabels: void }>({
  allureLabels: [
    // eslint-disable-next-line no-empty-pattern
    async ({}, use) => {
      await label("testType", "e2e");
      await use();
    },
    { auto: true }
  ]
});
export { expect } from "@playwright/test";
