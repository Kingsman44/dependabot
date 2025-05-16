import { test as base, expect } from "@playwright/test";
import { Smocker } from "@support/mocks/smocker";
import { mocks } from "@support/mocks/mocks";
import { user } from "@support/user";
import { expectResponseOk } from "@support/util";

import randomstring from "randomstring";
import * as allure from "allure-js-commons";

const authHeader = user.basicAuthHeader;

const test = base.extend<{ projectName: string; smocker: Smocker; metricsResponse: string }>({
  projectName: async ({}, use) => {
    const projectName = randomstring.generate({ length: 10, charset: "alphabetic" });
    await allure.label("projectName", projectName);
    await use(projectName);
  },
  smocker: [
    async ({ projectName }, use) => {
      const smocker = await new Smocker().init();
      await smocker.add(mocks.registerProject(projectName));

      await use(smocker);

      await smocker.verify();
      await smocker.dispose();
    },
    { auto: true }
  ],
  metricsResponse: async ({ request, projectName }, use) => {
    await request.post("/api/v2/projects", {
      headers: authHeader,
      data: { name: projectName }
    });
    const response = await request.get("/metrics", {
      headers: authHeader,
      data: { name: projectName }
    });

    expectResponseOk(response);
    await use(await response.text());
  }
});

test("returns vulnerability metrics", async ({ projectName, metricsResponse }) => {
  const gauge_regexp = (type: string, severity: string, project: string, status = "opened") => {
    return new RegExp(
      `vulnerabilities_${type}_count{severity="${severity}",project="${project}",status="${status}"} \\d+`
    );
  };

  ["low", "moderate", "high", "critical"].forEach((severity) => {
    expect(metricsResponse).toMatch(gauge_regexp("issue", severity, "all"));
    expect(metricsResponse).toMatch(gauge_regexp("issue", severity, projectName));
    expect(metricsResponse).toMatch(gauge_regexp("merge_request", severity, "all"));
    expect(metricsResponse).toMatch(gauge_regexp("merge_request", severity, projectName));
    expect(metricsResponse).toMatch(gauge_regexp("merge_request", severity, "all", "merged"));
    expect(metricsResponse).toMatch(gauge_regexp("merge_request", severity, projectName, "merged"));
  });
});

test("returns update job run metrics", async ({ projectName, metricsResponse }) => {
  const gauge_regexp = (type: string, project: string, ecosystem: string) => {
    return new RegExp(`update_runs_last_update_run_${type}{project="${project}",ecosystem="${ecosystem}"} \\d+`);
  };

  expect(metricsResponse).toMatch(gauge_regexp("at", projectName, "all"));
  expect(metricsResponse).toMatch(gauge_regexp("at", projectName, "bundler"));
  expect(metricsResponse).toMatch(gauge_regexp("duration", projectName, "all"));
  expect(metricsResponse).toMatch(gauge_regexp("duration", projectName, "bundler"));
});
