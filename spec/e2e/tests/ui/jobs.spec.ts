import { expect, test as base, APIRequestContext } from "@playwright/test";
import { SignInPage } from "@pages/signIn";
import { ProjectsPage } from "@pages/projects";

import { mocks } from "@support/mocks/mocks";
import { user } from "@support/user";
import { ProjectFabricator } from "@support/fabricators/projectFabricator";

import randomstring from "randomstring";
import * as allure from "allure-js-commons";
import { ContentType } from "allure-js-commons";

type JobSetup = {
  withGitRepo: boolean;
  projectName: string;
  projectFabricator: ProjectFabricator;
  projectsPage: ProjectsPage;
};

const updateJob = async (projectName: string, request: APIRequestContext) => {
  const response = await request.get(`/api/v2/projects/${projectName.replace("/", "%2F")}/update_jobs`, {
    headers: user.basicAuthHeader
  });
  const json = await response.json();

  return json[0];
};

const mergeRequest = async (projectName: string, request: APIRequestContext) => {
  const response = await request.get(`/api/v2/projects/${projectName.replace("/", "%2F")}/merge_requests`, {
    headers: user.basicAuthHeader
  });
  const json = await response.json();
  return json[0];
};

const test = base.extend<JobSetup>({
  withGitRepo: false,
  projectName: async ({}, use) => {
    const projectName = `root/${randomstring.generate({ length: 10, charset: "alphabetic" })}`;
    await allure.label("projectName", projectName);
    await use(projectName);
  },
  projectFabricator: [
    async ({ withGitRepo, projectName, request }, use) => {
      const fabricator = new ProjectFabricator(request, user);
      await fabricator.create(projectName, { withGitRepo });
      await use(fabricator);
    },
    { auto: true }
  ],
  projectsPage: [
    async ({ page, projectName }, use) => {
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

test("disables dependency update job", async ({ projectName, projectsPage, request }) => {
  await projectsPage.setUpdateJobState(projectName, "bundler", "/", false);

  expect(await projectsPage.updateJobDisabled(projectName, "bundler", "/")).toBe(true);
  expect((await updateJob(projectName, request))["enabled"]).toBe(false);
});

test.describe(() => {
  test.use({ withGitRepo: true });

  test("executes dependency update job", async ({ projectName, projectsPage, projectFabricator, request, page }) => {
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

    expect((await updateJob(projectName, request))["last_failures"]).toBe("");
    expect(await mergeRequest(projectName, request)).toMatchObject({
      package_ecosystem: "bundler",
      directory: "/",
      state: "opened",
      update_from: "faker-3.1.1",
      main_dependency: "faker"
    });
  });
});
