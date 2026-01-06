# frozen_string_literal: true

# :reek:TooManyConstants
class DependabotEcosystem
  BUNDLER = "bundler"
  COMPOSER = "composer"
  GO = "gomod"
  GRADLE = "gradle"
  MAVEN = "maven"
  NPM = "npm"
  NUGET = "nuget"
  BUN = "bun"
  PIP = "pip"
  CONDA = "conda"
  GIT = "gitsubmodule"
  MIX = "mix"
  CARGO = "cargo"
  SWFT = "swift"
  DEVCONTAINERS = "devcontainers"
  DOCKER_COMPOSE = "docker-compose"
  DOTNET_SDK = "dotnet-sdk"
  UV = "uv"
  HELM = "helm"

  PACKAGE_ECOSYSTEM_MAPPING = {
    NPM => Dependabot::NpmAndYarn::ECOSYSTEM,
    GO => Dependabot::GoModules::PACKAGE_MANAGER,
    MIX => Dependabot::Hex::PACKAGE_MANAGER,
    DOCKER_COMPOSE => Dependabot::DockerCompose::ECOSYSTEM,
    GIT => "submodules",
    DOTNET_SDK => Dependabot::DotnetSdk::DotNetSdkPackageManager::NAME
  }.freeze

  PACKAGE_MANAGER_MAPPING = {
    Dependabot::NpmAndYarn::ECOSYSTEM => NPM,
    Dependabot::GoModules::PACKAGE_MANAGER => GO,
    Dependabot::Hex::PACKAGE_MANAGER => MIX,
    Dependabot::DockerCompose::ECOSYSTEM => DOCKER_COMPOSE,
    Dependabot::DotnetSdk::DotNetSdkPackageManager::NAME => DOTNET_SDK,
    "submodules" => GIT
  }.freeze
end
