/// <reference types="node" />

/* eslint-disable @typescript-eslint/naming-convention */
import { readFileSync, writeFileSync } from "fs";
import { join, resolve } from "path";

import * as allure from "allure-js-commons";
import * as compose from "docker-compose";
import { dump, load } from "js-yaml";

import { adminUser } from "./adminUser";

const composeProjectName = process.env.COMPOSE_PROJECT_NAME || "dependabot";
const mockImage = process.env.MOCK_IMAGE || "registry.gitlab.com/dependabot-gitlab/ci-images/wiremock:3.13";
const gogsImage = process.env.GOGS_IMAGE || "registry.gitlab.com/dependabot-gitlab/ci-images/gogs:0.13";
const baseImage = process.env.APP_IMAGE || process.env.BASE_IMAGE || "andrcuns/dependabot-gitlab:nightly";
const updaterImagePattern =
  process.env.UPDATER_IMAGE_PATTERN || "andrcuns/dependabot-gitlab-%<package_ecosystem>s:nightly";
const updaterBundlerImage = updaterImagePattern.replace("%<package_ecosystem>s", "bundler");

const composeYml = (() => {
  const yml = load(readFileSync("docker-compose.yml") as any) as any;
  yml.services.wiremock = {
    image: mockImage,
    ports: ["443:443"]
  };
  yml.services.gogs = {
    healthcheck: {
      interval: "1s",
      retries: 10,
      timeout: "2s"
    },
    image: gogsImage
  };

  return dump(yml, {
    styles: {
      "!!null": "empty"
    }
  });
})();

const proxyImage = (() => {
  const yml = load(readFileSync("config/configs/proxy/values.yaml") as any) as any;

  return `${yml.image.repository}:${yml.image.tag}`;
})();

const composeEnv = {
  BASE_IMAGE: baseImage,
  SETTINGS__ANONYMOUS_ACCESS: "false",
  SETTINGS__CREDENTIAL_PROXY_ENABLED: "true",
  SETTINGS__DEPENDABOT_URL: "http://dependabot-gitlab.com",
  SETTINGS__GITHUB_ACCESS_TOKEN: process.env.GITHUB_ACCESS_TOKEN_TEST,
  SETTINGS__GITLAB_ACCESS_TOKEN: "e2e-test",
  SETTINGS__GITLAB_URL: "https://wiremock",
  SETTINGS__LOG_COLOR: "true",
  SETTINGS__LOG_LEVEL: process.env.SETTINGS__LOG_LEVEL || "info",
  SETTINGS__METRICS: "true",
  SETTINGS__PRINT_PROXY_LOGS: "true",
  SETTINGS__PROXY_IMAGE: proxyImage,
  SETTINGS__UI_LOGIN_RATE_LIMIT: "100",
  SETTINGS__UPDATE_RETRY: "0",
  UPDATER_IMAGE_PATTERN: updaterImagePattern
};

const certFilePath = async () => {
  if (process.env.GITLAB_SSL_CERT_FILE) return process.env.GITLAB_SSL_CERT_FILE;

  const resp = await fetch("https://gitlab.com/dependabot-gitlab/ci-images/-/raw/main/lib/wiremock/certs/cert.pem");
  const certPath = join(resolve(), "tmp", "wiremock-cert.pem");
  writeFileSync(certPath, await resp.text());

  return certPath;
};

const composeOpts = async () => {
  return {
    composeOptions: ["--project-name", composeProjectName],
    configAsString: composeYml,
    env: {
      ...process.env,
      ...composeEnv,
      GITLAB_SSL_CERT_FILE: await certFilePath()
    },
    log: false
  };
};

function userAlreadyExists(error: unknown) {
  const { err } = error as { err?: string };
  return err?.includes(`Username '${adminUser.name}' has already been taken`) === true;
}

export const setupE2eEnvironment = async () => {
  const options = await composeOpts();

  console.log("*** Setting up E2E environment ***");
  console.log("Pulling images...");
  await compose.pullAll({ ...options, commandOptions: ["--include-deps", "-q"] });
  console.log("  successfully pulled images");

  console.log("Starting services...");
  await compose.upAll({ ...options, commandOptions: ["--wait"] });
  console.log("  successfully started test environment");

  console.log("Pre-pull docker images...");
  await compose.exec("docker", `docker pull ${updaterBundlerImage}`, options);
  await compose.exec("docker", `docker pull ${proxyImage}`, options);
  console.log(`  successfully pulled '${updaterBundlerImage}' and '${proxyImage}' images`);

  try {
    console.log(`Creating admin user '${adminUser.name}'...`);
    await compose.exec(
      "web",
      `bundle exec rake dependabot:create_user[${adminUser.name},${adminUser.password},admin]`,
      options
    );
    console.log("  successfully created test user");
  } catch (error) {
    if (userAlreadyExists(error)) {
      console.log("  user already exists");
      return;
    }
    console.log("  failed to create test user");
    throw error;
  }
};

export const teardownE2eEnvironment = async () => {
  if (process.env.NO_TEARDOWN === "true") {
    console.log("*** NO_TEARDOWN is set to true, skipping teardown of E2E environment ***");
    return;
  }

  console.log("*** Tearing down E2E environment ***");
  console.log("Stopping services...");
  await compose.stop(await composeOpts());
  console.log("  successfully stopped test environment");
};

export const saveEnvironmentLogs = async () => {
  console.log("*** Saving environment logs ***");
  const options = await composeOpts();

  for (const service of ["migration", "web", "worker", "background-tasks", "wiremock", "gogs"]) {
    console.log(`  adding service '${service}' logs as report attachment`);
    await allure.globalAttachment(
      `${service}.log`,
      (await compose.logs(service, options)).out,
      allure.ContentType.TEXT
    );
  }
  console.log("  successfully saved environment logs");
};
