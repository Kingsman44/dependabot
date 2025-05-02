import { test as base, expect } from "@playwright/test";
import { Smocker } from "@support/mocks/smocker";
import { SignInPage } from "@pages/signIn";
import { ProjectsPage } from "@pages/projects";
import { mocks } from "@support/mocks/mocks";
import { user } from "@support/user";
import { expectResponseOk } from "@support/util";

import randomstring from "randomstring";

const authHeader = user.basicAuthHeader;

const test = base.extend<{ projectName: string; smocker: Smocker; projectsPage: ProjectsPage }>({
  projectName: async ({ request }, use) => {
    await use(randomstring.generate({ length: 10, charset: "alphabetic" }));
  },
  projectsPage: async ({ page }, use) => {
    await use(new ProjectsPage(page));
  },
  smocker: [
    async ({ projectName, request }, use) => {
      const smocker = await new Smocker().init();
      await smocker.reset();
      await smocker.add(mocks.registerProject(projectName));

      const response = await request.post("/api/v2/projects", {
        headers: authHeader,
        data: { name: projectName }
      });
      expectResponseOk(response);

      await use(smocker);
    },
    { auto: true }
  ]
});

test.beforeEach(async ({ page }) => {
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
