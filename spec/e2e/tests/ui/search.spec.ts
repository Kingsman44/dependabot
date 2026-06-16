import { test as base, expect } from "@playwright/test";
import { Wiremock } from "@support/mocks/wiremock";
import { SignInPage } from "@pages/signIn";
import { ProjectsPage } from "@pages/projects";
import type { User } from "@support/types/user";
import { UserFabricator } from "@support/fabricators/userFabricator";
import { mocks } from "@support/mocks/mocks";
import { expectResponseOk } from "@support/util";
import randomstring from "randomstring";
import * as allure from "allure-js-commons";

const test = base.extend<{ user: User; projectName: string; wiremock: Wiremock; projectsPage: ProjectsPage }>({
  user: async ({ request }, use) => {
    const fabricator = new UserFabricator(request);
    const user = await fabricator.create();
    await use(user);
  },
  // eslint-disable-next-line no-empty-pattern
  projectName: async ({}, use) => {
    const projectName = randomstring.generate({ charset: "alphabetic", length: 10 });
    await allure.parameter("projectName", projectName, { excluded: true });
    await use(projectName);
  },
  projectsPage: async ({ page }, use) => {
    await use(new ProjectsPage(page));
  },
  wiremock: [
    async ({ projectName, request, user }, use, testInfo) => {
      const wiremock = await new Wiremock(testInfo.title).init();
      await wiremock.add(mocks.registerProject(projectName));

      const response = await request.post("/api/v2/projects", {
        data: { name: projectName },
        headers: user.authHeader
      });
      expectResponseOk(response);

      await use(wiremock);
    },
    { auto: true }
  ]
});

test.beforeEach(async ({ page, user }) => {
  const signInPage = new SignInPage(page);
  await signInPage.visit();
  await signInPage.signIn(user.name, user.password);
});

test.afterEach(async ({ wiremock }) => {
  await wiremock.verify();
  await wiremock.dispose();
});

test("filters out only specific project", async ({ projectName, projectsPage }) => {
  await projectsPage.searchForProject(projectName);
  await projectsPage.expectProjectToBeVisible(projectName);

  expect
    .poll(() => projectsPage.projectEntries.count(), {
      intervals: [1000],
      message: "Project entries count",
      timeout: 5000
    })
    .toBe(1);
});
