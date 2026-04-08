# frozen_string_literal: true

describe Registries do
  subject(:registries_model) { described_class.new(registries) }

  let(:registries) do
    {
      "dockerhub" => {
        "type" => "docker_registry",
        "registry" => "registry.hub.docker.com",
        "username" => "${{DOCKER_USER}}",
        "password" => "${{DOCKER_PASS}}"
      },
      "npm" => {
        "type" => "npm_registry",
        "registry" => "https://npm.pkg.github.com",
        "token" => "${{NPM_TOKEN}}"
      }
    }
  end

  let(:env) do
    {
      "DOCKER_USER" => "octocat",
      "DOCKER_PASS" => "secret-password",
      "NPM_TOKEN" => "npm-secret-token"
    }
  end

  around do |example|
    with_env(env) { example.run }
  end

  describe "#secret_env_var_names" do
    it "returns all env var names referenced in ${{}} patterns" do
      expect(registries_model.secret_env_var_names).to eq(Set.new(%w[DOCKER_USER DOCKER_PASS NPM_TOKEN]))
    end

    context "with no registries" do
      let(:registries) { {} }

      it "returns empty set" do
        expect(registries_model.secret_env_var_names).to eq(Set.new)
      end
    end

    context "with no secret patterns" do
      let(:registries) do
        { "public" => { "type" => "docker_registry", "registry" => "ghcr.io" } }
      end

      it "returns empty set" do
        expect(registries_model.secret_env_var_names).to eq(Set.new)
      end
    end
  end

  describe "#select" do
    context "when with_secrets is true" do
      it "returns full credentials with secrets" do
        creds = registries_model.select(".*", with_secrets: true)

        expect(creds.map(&:to_h)).to contain_exactly(
          { "type" => "docker_registry", "registry" => "registry.hub.docker.com",
            "username" => "octocat", "password" => "secret-password" },
          { "type" => "npm_registry", "registry" => "https://npm.pkg.github.com",
            "token" => "npm-secret-token" }
        )
      end
    end

    context "when with_secrets is false" do
      it "removes auth fields but keeps username from credentials" do
        creds = registries_model.select(".*", with_secrets: false)

        expect(creds.map(&:to_h)).to contain_exactly(
          { "type" => "docker_registry", "registry" => "registry.hub.docker.com", "username" => "octocat" },
          { "type" => "npm_registry", "registry" => "https://npm.pkg.github.com" }
        )
      end
    end

    context "when with_secrets is not passed" do
      it "strips secrets by default" do
        creds = registries_model.select(".*")

        expect(creds.map(&:to_h)).to contain_exactly(
          { "type" => "docker_registry", "registry" => "registry.hub.docker.com", "username" => "octocat" },
          { "type" => "npm_registry", "registry" => "https://npm.pkg.github.com" }
        )
      end
    end
  end
end
