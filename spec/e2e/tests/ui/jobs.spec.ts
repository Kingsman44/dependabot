import { expect, test as base, APIRequestContext } from "@playwright/test";

import { SignInPage } from "@pages/signIn";
import { ProjectsPage } from "@pages/projects";

import { User } from "@support/types/user";
import { UserFabricator } from "@support/fabricators/userFabricator";
import { ProjectFabricator } from "@support/fabricators/projectFabricator";
import { mocks } from "@support/mocks/mocks";

import randomstring from "randomstring";
import * as allure from "allure-js-commons";
import { ContentType } from "allure-js-commons";

type JobSetup = {
  withGitRepo: boolean;
  user: User;
  projectName: string;
  projectFabricator: ProjectFabricator;
  projectsPage: ProjectsPage;
};

const updateJob = async (projectName: string, request: APIRequestContext, user: User) => {
  const response = await request.get(`/api/v2/projects/${projectName.replace("/", "%2F")}/update_jobs`, {
    headers: user.authHeader
  });
  const json = await response.json();

  return json[0];
};

const mergeRequest = async (projectName: string, request: APIRequestContext, user: User) => {
  const response = await request.get(`/api/v2/projects/${projectName.replace("/", "%2F")}/merge_requests`, {
    headers: user.authHeader
  });
  const json = await response.json();
  return json[0];
};

const test = base.extend<JobSetup>({
  withGitRepo: false,
  user: async ({ request }, use) => {
    const fabricator = new UserFabricator(request);
    const user = await fabricator.create();
    await use(user);
  },
  projectName: async ({}, use) => {
    const projectName = `root/${randomstring.generate({ length: 10, charset: "alphabetic" })}`;
    await allure.label("projectName", projectName);
    await use(projectName);
  },
  projectFabricator: [
    async ({ withGitRepo, projectName, request, user }, use) => {
      const fabricator = new ProjectFabricator(request, user);
      await fabricator.create(projectName, { withGitRepo });
      await use(fabricator);
    },
    { auto: true }
  ],
  projectsPage: [
    async ({ page, projectName, user }, use) => {
      const signInPage = new SignInPage(page);
      await signInPage.visit();
      await signInPage.signIn(user.name, user.password);

      const projectsPage = new ProjectsPage(page);
      await projectsPage.searchForProject(projectName);
      await projectsPage.expectProjectToBeVisible(projectName);
      await use(projectsPage);
    },
    { auto: true }
  ]
});

test.afterEach(async ({ projectFabricator }) => {
  const sessionInfo = await projectFabricator.smocker.sessionInfo();

  await allure.attachment("mock-session", sessionInfo, ContentType.JSON);
  await projectFabricator.dispose();
});

test("disables dependency update job", async ({ projectName, projectsPage, request, user }) => {
  await projectsPage.setUpdateJobState(projectName, "bundler", "/", false);

  await expect(await projectsPage.jobStateToggle(projectName, "bundler", "/")).not.toBeChecked();
  expect((await updateJob(projectName, request, user))["enabled"]).toBe(false);
});

test.describe(() => {
  test.use({ withGitRepo: true });

  test("executes dependency update job", async ({
    projectName,
    projectsPage,
    projectFabricator,
    request,
    user,
    page
  }) => {
    test.slow(); // this spec is executing dependency update job which also requires pulling docker image

    const smocker = projectFabricator.smocker;
    await smocker.add(mocks.updateDependencies(projectName));
    await projectsPage.triggerUpdateJob(projectName, "bundler", "/");

    await expect
      .poll(
        async () => {
          await page.reload();
          await projectsPage.searchForProject(projectName);
          return await projectsPage.updateJobStatus(projectName, "bundler", "/");
        },
        {
          message: "Expected update job to be executed",
          timeout: 60_000,
          intervals: [5_000]
        }
      )
      .toBe("success");

    expect((await updateJob(projectName, request, user))["last_failures"]).toBe("");
    expect(await mergeRequest(projectName, request, user)).toMatchObject({
      package_ecosystem: "bundler",
      directory: "/",
      state: "opened",
      update_from: "faker-3.1.1",
      main_dependency: "faker"
    });
  });
});
