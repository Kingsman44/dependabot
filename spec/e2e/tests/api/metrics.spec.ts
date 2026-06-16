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
      data: { name: projectName },
      headers: user.authHeader
    });
    const response = await request.get("/metrics", {
      data: { name: projectName },
      headers: user.authHeader
    });

    expectResponseOk(response);
    await use(await response.text());
  },
  projectName: async ({}, use) => {
    const projectName = randomstring.generate({ charset: "alphabetic", length: 10 });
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
  const gaugeRegexp = ({
    type,
    severity,
    project,
    status = "opened"
  }: {
    project: string;
    severity: string;
    status?: string;
    type: string;
  }) => {
    return new RegExp(
      `vulnerabilities_${type}_count{severity="${severity}",project="${project}",status="${status}"} \\d+`
    );
  };

  ["low", "moderate", "high", "critical"].forEach((severity) => {
    expect(metricsResponse).toMatch(gaugeRegexp({ type: "issue", severity, project: "all" }));
    expect(metricsResponse).toMatch(gaugeRegexp({ type: "issue", severity, project: projectName }));
    expect(metricsResponse).toMatch(gaugeRegexp({ type: "merge_request", severity, project: "all" }));
    expect(metricsResponse).toMatch(gaugeRegexp({ type: "merge_request", severity, project: projectName }));
    expect(metricsResponse).toMatch(gaugeRegexp({ type: "merge_request", severity, project: "all", status: "merged" }));
    expect(metricsResponse).toMatch(
      gaugeRegexp({ type: "merge_request", severity, project: projectName, status: "merged" })
    );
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
