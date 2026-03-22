import { stat } from "fs";

import { Locator, Page, expect } from "@playwright/test";

import { defaultNamespace } from "../support/mocks/gogs";

export class ProjectsPage {
  public readonly projectEntries: Locator;

  private readonly page: Page;
  private readonly newProjectButton: Locator;
  private readonly searchInput: Locator;
  private readonly searchButton: Locator;
  private readonly projectInput: Locator;
  private readonly tokenInput: Locator;
  private readonly addButton: Locator;
  private readonly alertMessage: Locator;

  constructor(page: Page) {
    this.page = page;
    this.newProjectButton = page.locator("id=new-project");
    this.searchInput = page.getByTestId("search-input");
    this.searchButton = page.getByTestId("search-button");
    this.projectInput = page.locator("id=project-name");
    this.tokenInput = page.locator("id=access-token");
    this.addButton = page.getByRole("button", { name: "Add project" });
    this.projectEntries = page.getByTestId("project-entry");
    this.alertMessage = page.getByTestId("alert-message");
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

    await expect(this.projectEntry(projectName)).toBeVisible();
  }

  async setUpdateJobState(projectName: string, ecosystem: string, directory: string, state: boolean) {
    const toggle = await this.jobStateToggle(projectName, ecosystem, directory);
    await toggle.setChecked(state);
  }

  async jobStateToggle(projectName: string, ecosystem: string, directory: string) {
    const entry = await this.jobEntry(projectName, ecosystem, directory);
    return entry.locator("data-testid=toggle-switch");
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

  private projectEntry(projectName: string) {
    return this.page.locator(`[data-testid="project-entry"][data-project-name="${projectName}"]`);
  }

  // Navigate to the project detail page and return the job row locator.
  // Job entries live on the per-project detail page (/projects/:id).
  private async jobEntry(projectName: string, ecosystem: string, directory: string) {
    // Navigate to the detail page by clicking the project name link
    await this.projectEntry(projectName).locator("a").first().click();
    await this.page.waitForURL(/\/projects\/\d+/);

    const locator = this.page.locator(`[data-testid="job-entry"][data-job-key="${ecosystem}-${directory}"]`);
    await expect(locator).toBeVisible();

    return locator;
  }
}
