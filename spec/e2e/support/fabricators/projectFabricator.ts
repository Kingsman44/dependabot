import { APIRequestContext, APIResponse, expect } from "@playwright/test";
import { Smocker } from "../smocker";

export class ProjectFabricator {
  readonly headers: { [key: string]: string };

  request: APIRequestContext;

  constructor(request: APIRequestContext, user) {
    this.request = request;
    this.headers = {
      "Content-Type": "application/json",
      ...user.basicAuthHeader
    };
  }

  async create(projectName: string, token?: string) {
    const smocker = await new Smocker(projectName).init();

    await smocker.reset();
    await smocker.add([{ name: "project" }, { name: "hook" }, { name: "set_hook" }, { name: "raw_config" }]);

    const response = await this.request.post("/api/v2/projects", {
      headers: this.headers,
      data: { project_name: projectName, gitlab_access_token: token }
    });
    const responseJson = await response.json();
    this.errorIfNotOk(response);

    return responseJson;
  }

  errorIfNotOk(response: APIResponse) {
    expect(response.ok(), `Expected response to be ok, but was ${response.status()}`).toBeTruthy();
  }
}
