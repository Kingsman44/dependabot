import { Locator, Page, expect } from "@playwright/test";
import { defaultNamespace } from "../support/mocks/gogs";

export class ProjectsPage {
  private readonly page: Page;

  private readonly newProjectButton: Locator;
  private readonly searchInput: Locator;
  private readonly searchButton: Locator;
  private readonly projectInput: Locator;
  private readonly tokenInput: Locator;
  private readonly addButton: Locator;
  private readonly alertMessage: Locator;

  public readonly projectEntries: Locator;

  constructor(page: Page) {
    this.page = page;
    this.newProjectButton = page.locator("id=new-project");
    this.searchInput = page.locator("id=search-input");
    this.searchButton = page.locator("id=search-button");
    this.projectInput = page.locator("id=project_name");
    this.tokenInput = page.locator("id=access_token");
    this.addButton = page.locator("id=add_project");
    this.projectEntries = page.locator("data-testid=project-entry");
    this.alertMessage = page.locator("id=alert-message");
  }

  async visit() {
    await this.page.goto("/projects");
  }

  async expectPageToBeVisible() {
    await expect(this.page).toHaveTitle(/Dependabot GitLab/);
    await expect(this.newProjectButton).toBeVisible();
  }

  async expectProjectToBeVisible(projectName: string) {
    await expect(this.page.getByText(projectName)).toBeVisible();
  }

  async expectProjectAddedMessageToBeVisible() {
    await expect(this.alertMessage).toBeVisible();
    await expect(this.alertMessage).toHaveText(/Project added successfully!/);
  }

  async addProject(projectName: string, token?: string) {
    await this.newProjectButton.click();

    await this.projectInput.fill(projectName);
    if (token) {
      await this.tokenInput.fill(token);
    }
    await this.addButton.click();
  }

  async searchForProject(projectName: string) {
    await this.searchInput.fill(projectName.replace(`${defaultNamespace}/`, ""));
    await this.searchButton.hover();
    await this.searchButton.click();

    if ((await this.projectEntries.count()) !== 0) {
      throw new Error("Expected to find single project");
    }
  }

  async setUpdateJobState(projectName: string, ecosystem: string, directory: string, state: boolean) {
    const toggle = await this.jobStateToggle(projectName, ecosystem, directory);
    await toggle.setChecked(state);
  }

  async expectUpdateJobToBeDisabled(projectName: string, ecosystem: string, directory: string) {
    const toggle = await this.jobStateToggle(projectName, ecosystem, directory);
    await expect(toggle).not.toBeChecked();
  }

  async triggerUpdateJob(projectName: string, ecosystem: string, directory: string) {
    const entry = await this.jobEntry(projectName, ecosystem, directory);
    await entry.locator("data-testid=execute-job-button").click();
  }

  async updateJobStatus(projectName: string, ecosystem: string, directory: string) {
    const entry = await this.jobEntry(projectName, ecosystem, directory);
    const status = await entry.locator(".status-icon").getAttribute("title");

    return status;
  }

  private async jobStateToggle(projectName: string, ecosystem: string, directory: string) {
    const entry = await this.jobEntry(projectName, ecosystem, directory);
    return entry.locator("data-testid=toggle-switch");
  }

  private async jobEntry(projectName: string, ecosystem: string, directory: string) {
    const projectEntry = this.page.locator(`[id="project-entry"][data-testid="${projectName}"]`);
    const jobEntry = projectEntry.locator(`[id="job-entry"][data-testid="${ecosystem}-${directory}"]`);
    if (!(await jobEntry.isVisible())) {
      throw new Error(`Job entry for project ${projectName}, ${ecosystem} and ${directory} not found`);
    }

    return jobEntry;
  }
}
