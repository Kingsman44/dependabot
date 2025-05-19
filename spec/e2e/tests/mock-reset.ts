import { test as setup } from "@playwright/test";
import { Wiremock } from "@support/mocks/wiremock";

setup("reset mock stubs", async () => {
  const mock = await new Wiremock("reset").init();
  await mock.reset();
});
