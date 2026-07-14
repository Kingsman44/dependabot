# frozen_string_literal: true

describe Configuration, :integration do
  let!(:project) { create(:project, config_yaml: config_yaml) }

  let(:persisted_project) { Project.find_by(name: project.name) }

  let(:docker_username) { "octocat" }
  let(:docker_parsed_username) { docker_username }
  let(:docker_password) { "${{DOCKER_PASSWORD}}" }
  let(:docker_parsed_password) { "docker-password-from-env" }

  let(:npm_token) { "${{NPM_TOKEN}}" }
  let(:npm_parsed_token) { "npm-token-from-env" }

  let(:hex_key) { "${{HEX_KEY}}" }
  let(:hex_fingerprint) { "${{HEX_FINGERPRINT}}" }
  let(:hex_parsed_key) { "key-from-env" }
  let(:hex_parsed_fingerprint) { "fingerprint-from-env" }

  let(:config_yaml) do
    <<~YAML
      version: 2
      registries:
        dockerhub:
          type: docker-registry
          url: registry.hub.docker.com
          username: #{docker_username}
          password: #{docker_password}
        npm:
          type: npm-registry
          url: https://npm.pkg.github.com
          token: #{npm_token}
        hex:
          type: hex-repository
          repo: private-repo
          url: https://private-repo.example.com
          auth-key: #{hex_key}
          public-key-fingerprint: #{hex_fingerprint}
      updates:
        - package-ecosystem: bundler
          directory: "/"
          schedule:
            interval: weekly
    YAML
  end

  let(:registries) do
    [
      {
        "type" => "docker_registry",
        "registry" => "registry.hub.docker.com",
        "username" => "octocat",
        "password" => docker_parsed_password
      },
      {
        "type" => "npm_registry",
        "registry" => "npm.pkg.github.com",
        "token" => npm_parsed_token
      },
      {
        "type" => "hex_repository",
        "repo" => "private-repo",
        "url" => "https://private-repo.example.com",
        "auth_key" => hex_parsed_key,
        "public_key_fingerprint" => hex_parsed_fingerprint
      }
    ]
  end

  describe "#updates", feature: "updates config" do
    it "returns persisted config" do
      expect(
        persisted_project.configuration.entry(package_ecosystem: "bundler").slice(:package_ecosystem, :directory)
      ).to eq(
        package_ecosystem: "bundler",
        directory: "/"
      )
    end

    context "with a multidirectory entry" do
      let(:config_yaml) do
        <<~YAML
          version: 2
          updates:
            - package-ecosystem: bundler
              name: monorepo
              directories:
                - /api
                - /apps/*
              schedule:
                interval: weekly
        YAML
      end

      it "finds exact and covered scopes", :aggregate_failures do
        configuration = persisted_project.configuration

        expect(configuration.entry(package_ecosystem: "bundler", directories: ["/apps/*", "/api"])).to be_present
        expect(configuration.entry_covering(package_ecosystem: "bundler", directories: ["/apps/web"])).to be_present
        expect(configuration.entry_covering(package_ecosystem: "bundler", directories: ["/docs"])).to be_nil
      end
    end

    context "with NuGet ecosystem" do
      let(:config_yaml) do
        <<~YAML
          version: 2
          updates:
            - package-ecosystem: nuget
              directory: "/"
              schedule:
                interval: weekly
        YAML
      end

      it "maps to registered package manager" do
        expect(persisted_project.configuration.entry(package_ecosystem: "nuget")).to include(
          package_ecosystem: "nuget", package_manager: "nuget"
        )
      end
    end
  end

  describe "#registries", feature: "registries config" do
    context "without value from environment variable" do
      let(:env) do
        {
          "DOCKER_PASSWORD" => docker_parsed_password,
          "NPM_TOKEN" => npm_parsed_token,
          "HEX_KEY" => hex_parsed_key,
          "HEX_FINGERPRINT" => hex_parsed_fingerprint
        }
      end

      around do |example|
        with_env(env) { example.run }
      end

      it "returns registries credentials" do
        expect(
          persisted_project.configuration.registries.select(".*", metadata: false).map(&:to_h)
        ).to match_array(registries)
      end
    end

    context "with value from environment variable" do
      let(:docker_username) { "${{DOCKERHUB_USERNAME}}" }
      let(:docker_parsed_username) { "octocat" }
      let(:docker_password) { "${{DOCKERHUB_PASSWORD}}" }
      let(:docker_parsed_password) { "docker-password" }

      let(:npm_token) { "${{NPM_TEST_TOKEN}}" }
      let(:npm_parsed_token) { "npm-token" }

      let(:hex_key) { "${{HEX_KEY}}" }
      let(:hex_parsed_key) { "key" }
      let(:hex_fingerprint) { "${{HEX_FINGERPRINT}}" }
      let(:hex_parsed_fingerprint) { "fingerprint" }

      let(:env) do
        {
          "DOCKERHUB_USERNAME" => docker_parsed_username,
          "DOCKERHUB_PASSWORD" => docker_parsed_password,
          "NPM_TEST_TOKEN" => npm_parsed_token,
          "HEX_KEY" => hex_parsed_key,
          "HEX_FINGERPRINT" => hex_parsed_fingerprint
        }
      end

      around do |example|
        with_env(env) { example.run }
      end

      it "returns registries credentials with correct password" do
        expect(
          persisted_project.configuration.registries.select(".*", metadata: false).map(&:to_h)
        ).to match_array(registries)
      end
    end
  end
end
