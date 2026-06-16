/* eslint-disable @typescript-eslint/naming-convention */
import type { APIRequestContext, APIResponse } from "@playwright/test";
import randomstring from "randomstring";

import type { User } from "../types/user";
import { adminUser } from "../adminUser";

export class UserFabricator {
  private readonly _headers: Record<string, string>;
  private readonly _request: APIRequestContext;

  constructor(request: APIRequestContext) {
    this._request = request;
    this._headers = {
      Authorization: `Basic ${btoa(`${adminUser.name}:${adminUser.password}`)}`,
      "Content-Type": "application/json"
    };
  }

  async dispose() {
    await this._request.dispose();
  }

  async create(role: "viewer" | "admin" = "admin"): Promise<User> {
    const username = randomstring.generate({ charset: "alphabetic", length: 10 });
    const password = randomstring.generate({ charset: "alphabetic", length: 10 });

    const response = await this._request.post("/api/v2/users", {
      data: { password, role, username },
      headers: this._headers
    });

    this.errorIfNotOk(response);

    return {
      authHeader: { Authorization: `Basic ${btoa(`${username}:${password}`)}` },
      name: username,
      password,
      role
    };
  }

  private errorIfNotOk(response: APIResponse) {
    if (response.ok()) return;

    throw new Error(`Expected response to be ok, was: ${response.status()}, ${response.statusText()}`);
  }
}
