import { test as setup } from '@playwright/test';
import { env } from "process";
import { teardownE2eEnvironment } from "@support/env-setup";

setup("stop environment", async () => {
  if (env.SETUP_E2E_ENVIRONMENT != "true") setup.skip();

  await teardownE2eEnvironment();
});
