/* eslint-disable no-empty-pattern */
import { test as base, expect } from "@playwright/test";
import { Wiremock } from "@support/mocks/wiremock";
import type { User } from "@support/types/user";
import { UserFabricator } from "@support/fabricators/userFabricator";
import { mocks } from "@support/mocks/mocks";
import { expectResponseOk } from "@support/util";
import randomstring from "randomstring";
import * as allure from "allure-js-commons";

const test = base.extend<{ user: User; projectName: string; wiremock: Wiremock; metricsResponse: string }>({
  metricsResponse: async ({ request, projectName, user }, use) => {
    await request.post("/api/v2/projects", {
      headers: user.authHeader,
      data: { name: projectName }
    });
    const response = await request.get("/metrics", {
      headers: user.authHeader,
      data: { name: projectName }
    });

    expectResponseOk(response);
    await use(await response.text());
  },
  projectName: async ({}, use) => {
    const projectName = randomstring.generate({ length: 10, charset: "alphabetic" });
    await allure.parameter("projectName", projectName, { excluded: true });
    await use(projectName);
  },
  user: async ({ request }, use) => {
    const fabricator = new UserFabricator(request);
    const user = await fabricator.create();
    await use(user);
  },
  wiremock: [
    async ({ projectName }, use, testInfo) => {
      const wiremock = await new Wiremock(testInfo.title).init();
      await wiremock.add(mocks.registerProject(projectName));

      await use(wiremock);

      try {
        await wiremock.verify();
      } finally {
        await wiremock.dispose();
      }
    },
    { auto: true }
  ]
});

test("returns vulnerability metrics", async ({ projectName, metricsResponse }) => {
  const gaugeRegexp = (type: string, severity: string, project: string, status = "opened") => {
    return new RegExp(
      `vulnerabilities_${type}_count{severity="${severity}",project="${project}",status="${status}"} \\d+`
    );
  };

  ["low", "moderate", "high", "critical"].forEach((severity) => {
    expect(metricsResponse).toMatch(gaugeRegexp("issue", severity, "all"));
    expect(metricsResponse).toMatch(gaugeRegexp("issue", severity, projectName));
    expect(metricsResponse).toMatch(gaugeRegexp("merge_request", severity, "all"));
    expect(metricsResponse).toMatch(gaugeRegexp("merge_request", severity, projectName));
    expect(metricsResponse).toMatch(gaugeRegexp("merge_request", severity, "all", "merged"));
    expect(metricsResponse).toMatch(gaugeRegexp("merge_request", severity, projectName, "merged"));
  });
});

test("returns update job run metrics", async ({ projectName, metricsResponse }) => {
  const gaugeRegexp = (type: string, project: string, ecosystem: string) => {
    return new RegExp(`update_runs_last_update_run_${type}{project="${project}",ecosystem="${ecosystem}"} \\d+`);
  };

  expect(metricsResponse).toMatch(gaugeRegexp("at", projectName, "all"));
  expect(metricsResponse).toMatch(gaugeRegexp("at", projectName, "bundler"));
  expect(metricsResponse).toMatch(gaugeRegexp("duration", projectName, "all"));
  expect(metricsResponse).toMatch(gaugeRegexp("duration", projectName, "bundler"));
});
