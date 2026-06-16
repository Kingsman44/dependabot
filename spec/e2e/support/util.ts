import * as playwright from "@playwright/test";

const { expect } = playwright;
type APIResponse = playwright.APIResponse;

export const expectResponseOk = (response: APIResponse) => {
  expect(response.ok(), `Expected response to be ok, was: ${response.status()}, ${response.statusText()}`).toBeTruthy();
};
