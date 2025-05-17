import { test as base } from "@playwright/test";
import { SignInPage } from "@pages/signIn";
import { ProjectsPage } from "@pages/projects";
import { Smocker } from "@support/mocks/smocker";
import { User } from "@support/types/user";
import { UserFabricator } from "@support/fabricators/userFabricator";
import { mocks } from "@support/mocks/mocks";

import randomstring from "randomstring";
import * as allure from "allure-js-commons";

const test = base.extend<{ projectName: string; smocker: Smocker; projectsPage: ProjectsPage; user: User }>({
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
  smocker: async ({}, use) => {
    const smocker = await new Smocker().init();
    await use(smocker);
  },
  projectsPage: async ({ page }, use) => {
    await use(new ProjectsPage(page));
  }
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

test("renders main page", async ({ projectsPage }) => {
  await projectsPage.expectPageToBeVisible();
});

test("adds new project without specific token", async ({ smocker, projectName, projectsPage }) => {
  await smocker.add(mocks.registerProject(projectName));
  await projectsPage.addProject(projectName);
  await projectsPage.expectProjectAddedMessageToBeVisible();

  await projectsPage.searchForProject(projectName);
  await projectsPage.expectProjectToBeVisible(projectName);
});

test("adds new project with specific token", async ({ smocker, projectName, projectsPage }) => {
  const token = "token";

  await smocker.add(mocks.registerProject(projectName));
  await projectsPage.addProject(projectName, token);
  await projectsPage.expectProjectAddedMessageToBeVisible();

  await projectsPage.searchForProject(projectName);
  await projectsPage.expectProjectToBeVisible(projectName);
});
