import * as playwright from "@playwright/test";

import { defaultNamespace } from "../support/mocks/gogs";

const { expect } = playwright;
type Locator = playwright.Locator;
type Page = playwright.Page;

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
    await expect(this.projectEntry(projectName)).toBeVisible();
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
  }

  async navigateToProject(projectName: string) {
    await this.projectEntry(projectName).getByTestId("project-url").click();
    await this.page.waitForURL(/\/projects\/\d+/);
  }

  private projectEntry(projectName: string) {
    return this.page.locator(`[data-testid="project-entry"][data-project-name="${projectName}"]`);
  }
}
