import { test } from "@playwright/test";
import { label } from "allure-js-commons";

test.beforeEach(async function labelTestType() {
  await label("testType", "e2e");
});

export { test };
export { expect } from "@playwright/test";
