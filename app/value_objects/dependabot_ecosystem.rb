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
  BAZEL = "bazel"
  JULIA = "julia"
  NIX = "nix"
  OPENTOFU = "opentofu"
  PRE_COMMIT = "pre-commit"
  RUST_TOOLCHAIN = "rust-toolchain"
  VCPKG = "vcpkg"
  APM = "apm"
  SBT = "sbt"

  PACKAGE_ECOSYSTEM_MAPPING = {
    NPM => Dependabot::NpmAndYarn::ECOSYSTEM,
    GO => Dependabot::GoModules::PACKAGE_MANAGER,
    MIX => Dependabot::Hex::PACKAGE_MANAGER,
    DOCKER_COMPOSE => Dependabot::DockerCompose::ECOSYSTEM,
    GIT => "submodules",
    DOTNET_SDK => Dependabot::DotnetSdk::DotNetSdkPackageManager::NAME,
    PRE_COMMIT => "pre_commit",
    RUST_TOOLCHAIN => "rust_toolchain"
  }.freeze

  PACKAGE_MANAGER_MAPPING = {
    Dependabot::NpmAndYarn::ECOSYSTEM => NPM,
    Dependabot::GoModules::PACKAGE_MANAGER => GO,
    Dependabot::Hex::PACKAGE_MANAGER => MIX,
    Dependabot::DockerCompose::ECOSYSTEM => DOCKER_COMPOSE,
    Dependabot::DotnetSdk::DotNetSdkPackageManager::NAME => DOTNET_SDK,
    "submodules" => GIT,
    "pre_commit" => PRE_COMMIT,
    "rust_toolchain" => RUST_TOOLCHAIN
  }.freeze
end
