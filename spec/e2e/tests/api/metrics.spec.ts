import { test as base, expect } from "@playwright/test";
import { Smocker } from "@support/mocks/smocker";
import { mocks } from "@support/mocks/mocks";
import { user } from "@support/user";
import { expectResponseOk } from "@support/util";

import randomstring from "randomstring";

const authHeader = user.basicAuthHeader;
const gauge_regexp = (type: string, severity: string, project: string, status = "opened") => {
  return new RegExp(
    `vulnerabilities_${type}_count{severity="${severity}",project="${project}",status="${status}"} \\d+`
  );
};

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

  ["low", "moderate", "high", "critical"].forEach((severity) => {
    expect(body).toMatch(gauge_regexp("issue", severity, "all"));
    expect(body).toMatch(gauge_regexp("issue", severity, projectName));
    expect(body).toMatch(gauge_regexp("merge_request", severity, "all"));
    expect(body).toMatch(gauge_regexp("merge_request", severity, projectName));
    expect(body).toMatch(gauge_regexp("merge_request", severity, "all", "merged"));
    expect(body).toMatch(gauge_regexp("merge_request", severity, projectName, "merged"));
  });
  expect(body).toMatch(new RegExp(`update_runs_last_update_run_at{project="${projectName}"} \\d+`));
});
