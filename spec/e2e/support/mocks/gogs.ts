/* eslint-disable @typescript-eslint/naming-convention */
/// <reference types="node" />
import { writeFileSync } from "fs";
import path from "path";

import * as playwright from "@playwright/test";
import { simpleGit } from "simple-git";
import tmp from "tmp";

import { expectResponseOk } from "../util";

import { gemFile, lockFile } from "./mocks";

const { request } = playwright;
type APIRequestContext = playwright.APIRequestContext;

export const defaultNamespace = "root";

export class Gogs {
  readonly baseUrl: string;
  readonly headers: { headers: Record<string, string> };
  readonly ci: boolean = process.env.CI === "true";

  context!: APIRequestContext;

  constructor() {
    this.baseUrl = process.env.MOCK_URL || "https://localhost";
    this.headers = {
      headers: {
        Authorization: "token 149f5d3c282198a31d3e65a1fa4c1e19085d7930",
        "Content-Type": "application/json",
        "X-Gogs-Event": "true"
      }
    };
  }

  async init() {
    this.context = await request.newContext({
      baseURL: this.baseUrl,
      ignoreHTTPSErrors: true
    });

    if (!this.ci) process.env.GIT_SSL_NO_VERIFY = "1";

    return this;
  }

  async dispose() {
    await this.context.dispose();
  }

  async createGitRepo(projectName: string) {
    const response = await this.context.post("/api/v1/user/repos", {
      ...this.headers,
      data: JSON.stringify({
        auto_init: true,
        name: projectName.replace(`${defaultNamespace}/`, ""),
        readme: "Default"
      })
    });
    expectResponseOk(response);
    await this.prepareGitRepo(projectName);
  }

  private async prepareGitRepo(projectName: string) {
    const { host } = new URL(this.baseUrl);
    if (!host) throw new Error(`Invalid Gogs base URL: ${this.baseUrl}`);

    const gitUrl = `https://root:root@${host}/${projectName}.git`;
    const tmpDir = tmp.dirSync({ unsafeCleanup: true });
    const repoPath = path.join(tmpDir.name, projectName.replace(`${defaultNamespace}/`, ""));

    const git = simpleGit({ baseDir: tmpDir.name });

    await git.clone(gitUrl);

    const userName = await git.cwd(repoPath).getConfig("user.name");
    if (!userName.value) {
      await git.cwd(repoPath).addConfig("user.name", "test");
      await git.cwd(repoPath).addConfig("user.email", "test@example.com");
    }

    writeFileSync(path.join(repoPath, "Gemfile"), gemFile);
    writeFileSync(path.join(repoPath, "Gemfile.lock"), lockFile);

    await git.cwd(repoPath).add(".");
    await git.cwd(repoPath).commit("Add dependency files");
    await git.cwd(repoPath).push();

    tmpDir.removeCallback();
  }
}
