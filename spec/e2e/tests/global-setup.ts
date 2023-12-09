import { test as setup } from '@playwright/test';
import { env } from "process";
import { setupE2eEnvironment } from "@support/env-setup";

setup("set-up environment", async () => {
  if (env.SETUP_E2E_ENVIRONMENT != "true") setup.skip();
  setup.slow();

  await setupE2eEnvironment();
});
