/* eslint-disable @typescript-eslint/naming-convention */
import { expect, test as base, APIRequestContext } from "@playwright/test";
import { SignInPage } from "@pages/signIn";
import { ProjectsPage } from "@pages/projects";
import { ProjectPage } from "@pages/project";
import { User } from "@support/types/user";
import { UserFabricator } from "@support/fabricators/userFabricator";
import { ProjectFabricator } from "@support/fabricators/projectFabricator";
import { mocks } from "@support/mocks/mocks";
import randomstring from "randomstring";
import * as allure from "allure-js-commons";

interface JobSetup {
  withGitRepo: boolean;
  withCodeowners: boolean;
  user: User;
  projectName: string;
  projectFabricator: ProjectFabricator;
  projectPage: ProjectPage;
}

let projectId: number;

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
  withCodeowners: false,
  user: async ({ request }, use) => {
    const fabricator = new UserFabricator(request);
    const user = await fabricator.create();
    await use(user);
  },
  // eslint-disable-next-line no-empty-pattern
  projectName: async ({}, use) => {
    const projectName = `root/${randomstring.generate({ length: 10, charset: "alphabetic" })}`;
    await allure.parameter("projectName", projectName, { excluded: true });
    await use(projectName);
  },
  projectFabricator: [
    async ({ withGitRepo, withCodeowners, projectName, request, user }, use, testInfo) => {
      const fabricator = new ProjectFabricator(request, user, testInfo.title);
      projectId = (await fabricator.create(projectName, { withGitRepo, withCodeowners })).id;
      await use(fabricator);
    },
    { auto: true }
  ],
  projectPage: async ({ page, user }, use) => {
    const signInPage = new SignInPage(page);
    await signInPage.visit();
    await signInPage.signIn(user.name, user.password);

    const projectPage = new ProjectPage(page);
    await projectPage.visit(projectId);
    await projectPage.expectPageToBeVisible();
    await use(projectPage);
  }
});

test.afterEach(async ({ projectFabricator }) => {
  await projectFabricator.dispose();
});

test("disables dependency update job", async ({ projectPage, request, projectName, user }) => {
  await projectPage.toggleJobState("bundler", "/");

  await expect(projectPage.jobStateToggle("bundler", "/")).not.toBeChecked();
  expect((await updateJob(projectName, request, user)).enabled).toBe(false);
});

test.describe(() => {
  test.use({ withGitRepo: true, withCodeowners: true });

  test("executes dependency update job", async ({
    projectName,
    projectPage,
    projectFabricator,
    request,
    user,
    page
  }) => {
    // this spec is executing dependency update job which also requires pulling docker image on the first run
    test.setTimeout(120_000);

    const wiremock = projectFabricator.wiremock;
    await wiremock.add(mocks.updateDependencies(projectName));
    await projectPage.triggerUpdateJob("bundler", "/");

    await expect
      .poll(
        async () => {
          await page.reload();
          return (await projectPage.updateJobStatusIcon("bundler", "/", "success")).isVisible();
        },
        {
          message: "Expected update job to finish successfully",
          timeout: 40_000,
          intervals: [5_000]
        }
      )
      .toBe(true);

    expect((await updateJob(projectName, request, user)).last_failures).toBe(null);
    expect(await mergeRequest(projectName, request, user)).toMatchObject({
      package_ecosystem: "bundler",
      directory: "/",
      state: "opened",
      update_from: "faker-3.1.1",
      main_dependency: "faker"
    });
    await wiremock.verify();
  });
});
