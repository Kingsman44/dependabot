import { test as setup } from "@support/test";
import { saveEnvironmentLogs, teardownE2eEnvironment } from "@support/env-setup";

setup("stop environment", async () => {
  await teardownE2eEnvironment();
  await saveEnvironmentLogs();
});
