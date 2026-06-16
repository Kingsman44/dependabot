/* eslint-disable @typescript-eslint/naming-convention */
import * as playwright from "@playwright/test";

import type { User } from "../types/user";
import { Wiremock } from "../mocks/wiremock";
import { Gogs } from "../mocks/gogs";
import { mocks } from "../mocks/mocks";

const { expect } = playwright;
type APIRequestContext = playwright.APIRequestContext;
type APIResponse = playwright.APIResponse;

export class ProjectFabricator {
  private _initialized: boolean;
  private _headers: Record<string, string>;
  private _wiremock: Wiremock;
  private _gogs: Gogs;
  private _request: APIRequestContext;

  constructor(request: APIRequestContext, user: User, scenarioName: string) {
    this._initialized = false;
    this._request = request;
    this._wiremock = new Wiremock(scenarioName);
    this._gogs = new Gogs();
    this._headers = {
      "Content-Type": "application/json",
      ...user.authHeader
    };
  }

  public get wiremock() {
    return this._wiremock;
  }

  async dispose() {
    await this._wiremock.dispose();
    await this._gogs.dispose();
  }

  async create(
    projectName: string,
    options: { token?: string; withGitRepo?: boolean; withCodeowners?: boolean } = { withGitRepo: false }
  ) {
    await this.init();

    await this._wiremock.add(mocks.registerProject(projectName, options.withCodeowners));

    if (options.withGitRepo) {
      await this._gogs.createGitRepo(projectName);
    }

    const response = await this._request.post("/api/v2/projects", {
      data: { gitlab_access_token: options?.token, name: projectName },
      headers: this._headers
    });
    const responseJson = await response.json();
    this.errorIfNotOk(response);

    return responseJson;
  }

  private errorIfNotOk(response: APIResponse) {
    expect(
      response.ok(),
      `Expected response to be ok, was: ${response.status()}, ${response.statusText()}`
    ).toBeTruthy();
  }

  private async init() {
    if (this._initialized) return;

    await this._wiremock.init();
    await this._gogs.init();
    this._initialized = true;
  }
}
