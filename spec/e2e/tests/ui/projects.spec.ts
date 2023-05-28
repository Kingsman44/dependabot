import { test } from "@playwright/test";
import { ProjectsPage } from "@pages/projects";

test("renders main page", async ({ page }) => {
  const projectsPage = new ProjectsPage(page);
  await projectsPage.visit();

  await projectsPage.expectPageToBeVisible();
});
