import type { Locator, Page } from "@playwright/test";

export class ProjectPage {
  private readonly page: Page;

  constructor(page: Page) {
    this.page = page;
  }

  async visit(projectId: number) {
    await this.page.goto(`/projects/${projectId}`);
  }

  async expectPageToBeVisible() {
    await this.page.waitForURL(/\/projects\/\d+/);
  }

  async toggleJobState(ecosystem: string, directory: string) {
    const toggle = this.jobStateToggle(ecosystem, directory);
    await toggle.click();
  }

  jobStateToggle(ecosystem: string, directory: string) {
    return this.jobEntry(ecosystem, directory).locator("data-testid=toggle-switch");
  }

  async triggerUpdateJob(ecosystem: string, directory: string) {
    await this.jobEntry(ecosystem, directory).locator("data-testid=execute-job-button").click();
  }

  async updateJobStatusIcon(ecosystem: string, directory: string, status: string) {
    return this.jobEntry(ecosystem, directory).locator(`svg:has(use[href*="status-${status}"])`);
  }

  private jobEntry(ecosystem: string, directory: string): Locator {
    return this.page.locator(`[data-testid="job-entry"][data-job-key="${ecosystem}-${directory}"]`);
  }
}
