import { test as base, expect } from "@playwright/test";
import { Smocker } from "@support/mocks/smocker";
import { SignInPage } from "@pages/signIn";
import { ProjectsPage } from "@pages/projects";
import { User } from "@support/types/user";
import { UserFabricator } from "@support/fabricators/userFabricator";
import { mocks } from "@support/mocks/mocks";
import { expectResponseOk } from "@support/util";

import randomstring from "randomstring";
import * as allure from "allure-js-commons";

const test = base.extend<{ user: User, projectName: string; smocker: Smocker; projectsPage: ProjectsPage }>({
  user: async ({ request }, use) => {
    const fabricator = new UserFabricator(request);
    const user = await fabricator.create();
    await use(user);
  },
  projectName: async ({}, use) => {
    const projectName = randomstring.generate({ length: 10, charset: "alphabetic" });
    await allure.label("projectName", projectName);
    await use(projectName);
  },
  projectsPage: async ({ page }, use) => {
    await use(new ProjectsPage(page));
  },
  smocker: [
    async ({ projectName, request, user }, use) => {
      const smocker = await new Smocker().init();
      await smocker.add(mocks.registerProject(projectName));

      const response = await request.post("/api/v2/projects", {
        headers: user.authHeader,
        data: { name: projectName }
      });
      expectResponseOk(response);

      await use(smocker);
    },
    { auto: true }
  ]
});

test.beforeEach(async ({ page, user }) => {
  const signInPage = new SignInPage(page);
  await signInPage.visit();
  await signInPage.signIn(user.name, user.password);
});

test.afterEach(async ({ smocker }) => {
  await smocker.verify();
  await smocker.dispose();
});

test("filters out only specific project", async ({ projectName, projectsPage }) => {
  await projectsPage.searchForProject(projectName);
  await projectsPage.expectProjectToBeVisible(projectName);

  expect
    .poll(() => projectsPage.projectEntries.count(), {
      message: "Project entries count",
      timeout: 5000,
      intervals: [1000]
    })
    .toBe(1);
});
