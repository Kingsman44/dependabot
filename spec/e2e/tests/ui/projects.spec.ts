/* eslint-disable no-empty-pattern */
import { test as base } from "@playwright/test";
import { SignInPage } from "@pages/signIn";
import { ProjectsPage } from "@pages/projects";
import { Wiremock } from "@support/mocks/wiremock";
import type { User } from "@support/types/user";
import { UserFabricator } from "@support/fabricators/userFabricator";
import { mocks } from "@support/mocks/mocks";
import randomstring from "randomstring";
import * as allure from "allure-js-commons";

const test = base.extend<{ projectName: string; wiremock: Wiremock; projectsPage: ProjectsPage; user: User }>({
  projectName: async ({}, use) => {
    const projectName = randomstring.generate({ length: 10, charset: "alphabetic" });
    await allure.parameter("projectName", projectName, { excluded: true });
    await use(projectName);
  },
  projectsPage: async ({ page }, use) => {
    await use(new ProjectsPage(page));
  },
  user: async ({ request }, use) => {
    const fabricator = new UserFabricator(request);
    const user = await fabricator.create();
    await use(user);
  },
  wiremock: async ({}, use, testInfo) => {
    const wiremock = await new Wiremock(testInfo.title).init();
    await use(wiremock);
  }
});

test.beforeEach(async ({ page, user }) => {
  const signInPage = new SignInPage(page);
  await signInPage.visit();
  await signInPage.signIn(user.name, user.password);
});

test.afterEach(async ({ wiremock }) => {
  try {
    await wiremock.verify();
  } finally {
    await wiremock.dispose();
  }
});

test("renders main page", async ({ projectsPage }) => {
  await projectsPage.expectPageToBeVisible();
});

test("adds new project without specific token", async ({ wiremock, projectName, projectsPage }) => {
  await wiremock.add(mocks.registerProject(projectName));
  await projectsPage.addProject(projectName);
  await projectsPage.expectProjectAddedMessageToBeVisible();

  await projectsPage.searchForProject(projectName);
  await projectsPage.expectProjectToBeVisible(projectName);
});

test("adds new project with specific token", async ({ wiremock, projectName, projectsPage }) => {
  const token = "token";

  await wiremock.add(mocks.registerProject(projectName));
  await projectsPage.addProject(projectName, token);
  await projectsPage.expectProjectAddedMessageToBeVisible();

  await projectsPage.searchForProject(projectName);
  await projectsPage.expectProjectToBeVisible(projectName);
});
