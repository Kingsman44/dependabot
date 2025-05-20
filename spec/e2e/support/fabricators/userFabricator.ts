/* eslint-disable @typescript-eslint/naming-convention */
import { APIRequestContext, APIResponse } from "@playwright/test";
import randomstring from "randomstring";

import { User } from "../types/user";
import { adminUser } from "../adminUser";

export class UserFabricator {
  private readonly _headers: Record<string, string>;
  private readonly _request: APIRequestContext;

  constructor(request: APIRequestContext) {
    this._request = request;
    this._headers = {
      "Content-Type": "application/json",
      Authorization: `Basic ${btoa(`${adminUser.name}:${adminUser.password}`)}`
    };
  }

  async dispose() {
    await this._request.dispose();
  }

  async create(role: "viewer" | "admin" = "admin"): Promise<User> {
    const username = randomstring.generate({ length: 10, charset: "alphabetic" });
    const password = randomstring.generate({ length: 10, charset: "alphabetic" });

    const response = await this._request.post("/api/v2/users", {
      headers: this._headers,
      data: { username, password, role }
    });

    this.errorIfNotOk(response);

    return {
      name: username,
      password,
      role,
      authHeader: { Authorization: `Basic ${btoa(`${username}:${password}`)}` }
    };
  }

  private errorIfNotOk(response: APIResponse) {
    if (response.ok()) return;

    throw new Error(`Expected response to be ok, was: ${response.status()}, ${response.statusText()}`);
  }
}
