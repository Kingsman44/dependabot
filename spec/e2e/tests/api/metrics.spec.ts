import { test as base, expect } from "@playwright/test";
import { Smocker } from "@support/mocks/smocker";
import { mocks } from "@support/mocks/mocks";
import { user } from "@support/user";
import { expectResponseOk } from "@support/util";

import randomstring from "randomstring";

const authHeader = user.basicAuthHeader;

const test = base.extend<{ projectName: string; smocker: Smocker }>({
  projectName: async ({}, use) => {
    await use(randomstring.generate({ length: 10, charset: "alphabetic" }));
  },
  smocker: [
    async ({ projectName }, use) => {
      const smocker = await new Smocker().init();
      await smocker.reset();
      await smocker.add(mocks.registerProject(projectName));

      await use(smocker);

      await smocker.verify();
      await smocker.dispose();
    },
    { auto: true }
  ]
});

test("returns prometheus format metrics", async ({ request, projectName }) => {
  await request.post("/api/v2/projects", {
    headers: authHeader,
    data: { project_name: projectName }
  });
  const response = await request.get("/metrics", {
    headers: authHeader,
    data: { project_name: projectName }
  });

  expectResponseOk(response);
  const body = await response.text();

  expect(body).toMatch(/vulnerabilities_total_count{severity="(low|moderate|high|critical)",project="all"}\s+\d+/);
  expect(body).toMatch(new RegExp(`vulnerabilities_total_count{severity="all",project="${projectName}"}\\s+\\d+`));
  expect(body).toMatch(new RegExp(`update_runs_last_update_run_at{project="${projectName}"}\\s+\\d+`));
});
