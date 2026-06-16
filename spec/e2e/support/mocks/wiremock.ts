/* eslint-disable @typescript-eslint/naming-convention */
import { randomInt } from "crypto";
import { readFileSync } from "fs";

import Handlebars from "handlebars";
import yaml from "js-yaml";
import * as playwright from "@playwright/test";

import { expectResponseOk } from "../util";

const { expect, request } = playwright;
type APIRequestContext = playwright.APIRequestContext;

export class Wiremock {
  readonly session!: string;
  context!: APIRequestContext;

  private readonly baseUrl: string;
  private readonly headers: { headers: Record<string, string> };
  private readonly scenarioName: string;
  private readonly mappingIds: string[];

  constructor(scenarioName: string) {
    this.baseUrl = `${process.env.MOCK_URL || "https://localhost"}`;
    this.headers = { headers: { "Content-Type": "application/json" } };
    this.scenarioName = scenarioName;
    this.mappingIds = [];
  }

  async init() {
    if (this.context) return this;

    this.context = await request.newContext({
      baseURL: this.baseUrl,
      ignoreHTTPSErrors: process.env.CI !== "true"
    });

    return this;
  }

  async add(params: { projectName?: string; definitions: { name: string; type?: string; params?: object }[] }) {
    const stubDefinitions = this.definitionYml(params.projectName, params.definitions);
    const stubs = yaml.load(stubDefinitions) as any[];

    await Promise.all(
      stubs.map(async (stub) => {
        const response = await this.context.post("/__admin/mappings", {
          ...this.headers,
          data: JSON.stringify({ ...stub, scenarioName: this.scenarioName })
        });
        expectResponseOk(response);
        this.mappingIds.push((await response.json()).id);
      })
    );
  }

  async verify() {
    expect(await this.unmatchedRequests()).toEqual([]);
    expect(await this.unmatchedStubs()).toEqual([]);
  }

  async reset() {
    const response = await this.context.post("/__admin/mappings/reset");
    expectResponseOk(response);
  }

  async dispose() {
    await Promise.all(this.mappingIds.map((id) => this.context.delete(`/__admin/mappings/${id}`)));
    await this.context.dispose();
  }

  private async unmatchedRequests() {
    const response = await this.context.get("/__admin/requests?unmatched=true");
    expectResponseOk(response);

    return (await response.json()).requests.filter(
      (request: any) => request.stubMapping.scenarioName === this.scenarioName
    );
  }

  private async unmatchedStubs() {
    const response = await this.context.get("/__admin/mappings/unmatched");
    expectResponseOk(response);

    return (await response.json()).mappings.filter((mapping: any) => mapping.scenarioName === this.scenarioName);
  }

  private defaultMockParams(projectName: string | undefined) {
    if (!projectName) return {};

    return {
      id: randomInt(1000000),
      iid: randomInt(1000000),
      project_name: projectName.replace("/", "%2F")
    };
  }

  private definitionYml(
    projectName: string | undefined,
    definitions: { name: string; type?: string; params?: object }[]
  ) {
    const definitionYmls = definitions.map((definition) => {
      const fileName = `spec/fixture/${definition.type || "gitlab"}/mocks/dynamic/${definition.name}.yml`;
      const template = Handlebars.compile(readFileSync(fileName).toString(), { noEscape: true });

      return template({ ...this.defaultMockParams(projectName), ...definition.params });
    });

    return definitionYmls.join("\n");
  }
}
