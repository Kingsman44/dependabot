/* eslint-disable @typescript-eslint/naming-convention */
/* eslint-disable no-empty-pattern */
import { test as base, expect } from "@playwright/test";
import { Wiremock } from "@support/mocks/wiremock";
import type { User } from "@support/types/user";
import { UserFabricator } from "@support/fabricators/userFabricator";
import { mocks } from "@support/mocks/mocks";
import { expectResponseOk } from "@support/util";
import randomstring from "randomstring";
import * as allure from "allure-js-commons";

const test = base.extend<{ user: User; projectName: string; wiremock: Wiremock }>({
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

test("adds new project without specific token", async ({ request, projectName, user }) => {
  const response = await request.post("/api/v2/projects", {
    data: { name: projectName },
    headers: user.authHeader
  });

  expectResponseOk(response);
  expect((await response.json()).name).toEqual(projectName);
});

test("adds new project with specific token", async ({ request, projectName, user }) => {
  const response = await request.post("/api/v2/projects", {
    data: { gitlab_access_token: "token", name: projectName },
    headers: user.authHeader
  });

  expectResponseOk(response);
  expect((await response.json()).name).toEqual(projectName);
});
