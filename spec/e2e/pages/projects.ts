import { Locator, Page, expect } from "@playwright/test";

export class ProjectsPage {
  readonly page: Page;
  readonly projectInput: Locator;
  readonly tokenInput: Locator;
  readonly addButton: Locator;

  constructor(page: Page) {
    this.page = page;
    this.projectInput = page.locator("#project_name");
    this.tokenInput = page.locator("#access_token");
    this.addButton = page.locator("#add_project");
  }

  async visit() {
    await this.page.goto("/projects");
  }

  async expectPageToBeVisible() {
    await expect(this.page).toHaveTitle(/Dependabot Gitlab/);
    await expect(this.projectInput).toBeVisible();
    await expect(this.tokenInput).toBeVisible();
  }

  async addProject(projectName: string, token: string | undefined) {
    this.projectInput.fill(projectName);
    if (token) {
      this.tokenInput.fill(token);
    }

    await this.addButton.click();
  }
}
