import { v2 as compose } from "docker-compose";
import { env } from "process";
import { readFileSync } from "fs";
import yaml from "js-yaml";

const compose_project_name = env.COMPOSE_PROJECT_NAME || "dependabot";
const mock_image = env.MOCK_IMAGE || "thiht/smocker:0.18.2";
const image_tag = env.CURRENT_TAG || "latest";
const image_name = env.APP_IMAGE_NAME;
const base_image = image_name ? `${image_name}:${image_tag}` : undefined;

const compose_yml = () => {
  const yml = yaml.load(readFileSync("docker-compose.yml") as any) as any;
  yml["services"]["gitlab"] = {
    image: mock_image,
    ports: ["8081:8081"]
  };

  return yaml.dump(yml, {
    styles: {
      "!!null": "empty"
    }
  });
};

const compose_env = {
  BASE_IMAGE: base_image,
  UPDATER_IMAGE_PATTERN: image_name ? `${image_name}-%<package_ecosystem>s:${image_tag}` : undefined,
  SETTINGS__GITLAB_URL: "http://gitlab:8080",
  SETTINGS__DEPENDABOT_URL: "http://dependabot-gitlab.com",
  SETTINGS__GITLAB_ACCESS_TOKEN: "e2e-test",
  SETTINGS__GITHUB_ACCESS_TOKEN: env.GITHUB_ACCESS_TOKEN_TEST,
  SETTINGS__LOG_COLOR: "true",
  REDIS_EXTRA_FLAGS: "--protected-mode no"
};

const compose_opts: compose.IDockerComposeOptions = {
  env: { ...env, ...compose_env },
  configAsString: compose_yml(),
  composeOptions: ["--project-name", compose_project_name],
  log: false
};

async function globalSetup() {
  if (!(env.CI || env.SETUP_E2E_ENVIRONMENT === "true")) {
    console.log("Skipping E2E environment setup...");
    return;
  }

  console.log("*** Setting up E2E environment ***");
  console.log("Pulling images...");
  await compose.pullAll({ ...compose_opts, commandOptions: ["--include-deps", "-q"] });
  console.log("  successfully pulled images");

  console.log("Starting services...");
  await compose.upAll({ ...compose_opts, commandOptions: ["--wait"] });
  console.log("  successfully started test environment");
}

export default globalSetup;
