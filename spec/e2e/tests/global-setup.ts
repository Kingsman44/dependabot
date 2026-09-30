import { test as setup } from "@support/test";
import { setupE2eEnvironment } from "@support/env-setup";

setup("set-up environment", async () => {
  setup.setTimeout(180_000);

  await setupE2eEnvironment();
});
