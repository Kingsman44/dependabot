import { Locator, Page, expect } from "@playwright/test";

export class ProjectsPage {
  private readonly page: Page;

  private readonly newProjectButton: Locator;
  private readonly searchInput: Locator;
  private readonly searchButton: Locator;

  constructor(page: Page) {
    this.page = page;
    this.newProjectButton = page.locator("id=add_new_project");
    this.searchInput = page.locator("id=search-input");
    this.searchButton = page.locator("id=search-submit");
  }

  async visit() {
    await this.page.goto("/projects");
  }

  async expectPageToBeVisible() {
    await expect(this.page).toHaveTitle(/Dependabot GitLab/);
    await expect(this.newProjectButton).toBeVisible();
  }

  async goToNewProject() {
    await this.newProjectButton.click();
  }

  async expectProjectToBeVisible(projectName: string) {
    await expect(this.page.getByText(projectName)).toBeVisible();
  }

  async searchForProject(projectName: string) {
    await this.searchInput.fill(projectName);
    await this.searchButton.click();
  }

  async setUpdateJobState(projectName: string, ecosystem: string, directory: string, state: boolean) {
    const checkbox = this.page.locator(`data-testid=${projectName}-${ecosystem}-${directory}-toggle`);

    await checkbox.setChecked(state)
  }

  async triggerUpdateJob(projectName: string, ecosystem: string, directory: string) {
    const button = this.page.locator(`data-testid=${projectName}-${ecosystem}-${directory}-execute`);

    await button.click();
  }
}
