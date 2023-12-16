import { expect, test } from "@playwright/test";
import { SignInPage } from "@pages/signIn";
import { ProjectsPage } from "@pages/projects";
import { user } from "@support/user";
import { ProjectFabricator } from "@support/fabricators/projectFabricator";

import randomstring from "randomstring";

let projectName: string;

test.beforeEach(async ({ page, request }) => {
  projectName = randomstring.generate({ length: 10, charset: "alphabetic" });
  const projectFabricator = new ProjectFabricator(request, user);
  await projectFabricator.create(projectName);

  const signInPage = new SignInPage(page);
  await signInPage.visit();
  await signInPage.signIn(user.name, user.password);
});

test("allows to disable a job", async ({ page, request }) => {
  const projectsPage = new ProjectsPage(page);
  await projectsPage.searchForProject(projectName);
  await projectsPage.expectProjectToBeVisible(projectName);
  await projectsPage.setUpdateJobState(projectName, "bundler", "/", false);

  const response = await request.get(`/api/v2/projects/${projectName}/update_jobs`, {
    headers: user.basicAuthHeader
  });
  const responseJson = await response.json();

  expect(responseJson[0]["enabled"]).toBe(false);
});
