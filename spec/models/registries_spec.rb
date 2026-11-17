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
    context "when metadata is false" do
      it "returns full credentials with secrets" do
        creds = registries_model.select(".*", metadata: false)

        expect(creds.map(&:to_h)).to contain_exactly(
          { "type" => "docker_registry", "registry" => "registry.hub.docker.com",
            "username" => "octocat", "password" => "secret-password" },
          { "type" => "npm_registry", "registry" => "https://npm.pkg.github.com",
            "token" => "npm-secret-token" }
        )
      end
    end

    context "when metadata is true" do
      it "removes auth fields including username from credentials" do
        creds = registries_model.select(".*", metadata: true)

        expect(creds.map(&:to_h)).to contain_exactly(
          { "type" => "docker_registry", "registry" => "registry.hub.docker.com" },
          { "type" => "npm_registry", "registry" => "https://npm.pkg.github.com" }
        )
      end
    end

    context "when metadata is not passed" do
      it "strips secrets and usernames by default" do
        creds = registries_model.select(".*")

        expect(creds.map(&:to_h)).to contain_exactly(
          { "type" => "docker_registry", "registry" => "registry.hub.docker.com" },
          { "type" => "npm_registry", "registry" => "https://npm.pkg.github.com" }
        )
      end
    end

    context "with an OIDC registry" do
      let(:registries) do
        {
          "internal" => {
            "type" => "maven_repository",
            "url" => "https://artifacts.example.com/team/releases",
            "oidc-provider" => "internal-artifactory"
          }
        }
      end

      it "omits the profile selector from metadata" do
        expect(registries_model.select_names("*").map(&:to_h)).to eq(
          [{ "type" => "maven_repository", "url" => "https://artifacts.example.com/team/releases" }]
        )
      end

      context "with a normalized npm registry" do
        let(:registries) do
          { "internal" => {
            "type" => "npm_registry", "registry" => "artifacts.example.com/npm",
            "oidc-url" => "https://artifacts.example.com/npm", "oidc-provider" => "profile"
          } }
        end

        it "omits internal OIDC fields from metadata and proxy credentials" do
          metadata = registries_model.select_names("*").first.to_h
          full = registries_model.select_names("*", metadata: false, resolved_auth: { "internal" => {
            "token" => "short-lived-token"
          } }).first.to_h
          expect(metadata).to eq("type" => "npm_registry", "registry" => "artifacts.example.com/npm")
          expect(full).to eq(metadata.merge("token" => "short-lived-token"))
        end
      end

      context "with a RubyGems registry" do
        let(:registries) do
          { "internal" => {
            "type" => "rubygems_server", "host" => "https://artifacts.example.com/gems", "oidc-provider" => "profile"
          } }
        end

        it "keeps the exchanged token out of metadata and includes it only in resolved credentials" do
          metadata = registries_model.select_names("*").first.to_h
          full = registries_model.select_names("*", metadata: false, resolved_auth: {
            "internal" => { "token" => "jfrog-user:short-lived-token" }
          }).first.to_h

          expect(metadata).to eq("type" => "rubygems_server", "host" => "https://artifacts.example.com/gems")
          expect(full).to eq(metadata.merge("token" => "jfrog-user:short-lived-token"))
        end
      end

      it "selects OIDC registries by exact configured name" do
        expect(registries_model.oidc_registries(["internal.*"])).to be_empty
        expect(registries_model.oidc_registries(["internal"])).to have_key("internal")
      end

      it "requires a run-time credential resolution for full credentials" do
        expect { registries_model.select(".*", metadata: false) }
          .to raise_error(RegistryAuth::UnsupportedModeError)
      end

      it "converts resolved credentials to the existing Maven auth format" do
        credentials = registries_model.select(
          ".*",
          metadata: false,
          resolved_auth: { "internal" => { "username" => "jfrog-user", "password" => "short-lived-token" } }
        )

        expect(credentials.map(&:to_h)).to eq(
          [{
            "type" => "maven_repository",
            "url" => "https://artifacts.example.com/team/releases",
            "username" => "jfrog-user",
            "password" => "short-lived-token"
          }]
        )
      end
    end
  end
end
