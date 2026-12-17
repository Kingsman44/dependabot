# frozen_string_literal: true

describe Dependabot::Options::Registries do
  subject(:parsed_registries) { described_class.new(registries).transform }

  context "with correctly configured registries" do
    let(:registries) do
      {
        dockerhub: {
          type: "docker-registry",
          url: "https://registry.hub.docker.com",
          username: "octocat",
          password: "password"
        },
        npm: {
          type: "npm-registry",
          url: "https://npm.pkg.github.com",
          token: "${{NPM_TEST_TOKEN}}"
        }
      }
    end

    it "returns parsed registries" do
      expect(parsed_registries).to eq(
        {
          "dockerhub" => {
            "type" => "docker_registry",
            "registry" => "registry.hub.docker.com",
            "username" => "octocat",
            "password" => "password"
          },
          "npm" => {
            "type" => "npm_registry",
            "registry" => "npm.pkg.github.com",
            "token" => "${{NPM_TEST_TOKEN}}"
          }
        }
      )
    end
  end

  context "with invalid registry configurations" do
    let(:registries) do
      {
        maven: {
          type: "maven-repository",
          url: "https://maven-repo.com"
        },
        npm: {
          type: "npm-registry",
          url: "https://npm.pkg.github.com",
          username: "test"
        },
        npm_invalid: {
          type: "npm-registry",
          url: "https://npm.pkg.github.com",
          auth_token: "test"
        },
        hex: {
          type: "hex-organization",
          key: "key"
        },
        hex_repo: {
          repo: "private-repo",
          url: "https://private-repo.example.com",
          "auth-key": "key",
          "public-key-fingerprint": "fingerprint"
        }
      }
    end

    it "filters out incorrect configurations" do
      expect(parsed_registries).to eq(
        {
          "maven" => {
            "type" => "maven_repository",
            "url" => "https://maven-repo.com"
          }
        }
      )
    end
  end

  context "with hex-organizations registry" do
    let(:registries) do
      {
        hex: {
          type: "hex-organization",
          organization: "org",
          key: "key"
        }
      }
    end

    it "correctly transforms registry definition" do
      expect(parsed_registries).to eq({
        "hex" => {
          "type" => "hex_organization",
          "organization" => "org",
          "key" => "key"
        }
      })
    end
  end

  context "with hex-repository registry" do
    let(:registries) do
      {
        hex: {
          type: "hex-repository",
          repo: "private-repo",
          url: "https://private-repo.example.com",
          "auth-key": "key",
          "public-key-fingerprint": "fingerprint"
        }
      }
    end

    it "correctly transforms registry definition" do
      expect(parsed_registries).to eq({
        "hex" => {
          "type" => "hex_repository",
          "repo" => "private-repo",
          "url" => "https://private-repo.example.com",
          "auth_key" => "key",
          "public_key_fingerprint" => "fingerprint"
        }
      })
    end
  end

  context "with python-index registry" do
    let(:registries) do
      {
        python: {
          type: "python-index",
          url: "https://example.com/_packaging/my-feed/pypi/example",
          username: "octocat",
          password: "password",
          "replaces-base": true
        }
      }
    end

    it "correctly transforms registry definition" do
      expect(parsed_registries).to eq({
        "python" => {
          "type" => "python_index",
          "index-url" => "https://example.com/_packaging/my-feed/pypi/example",
          "token" => "octocat:password",
          "replaces-base" => true
        }
      })
    end
  end

  context "with nuget-feed registry" do
    let(:registries) do
      {
        nuget: {
          type: "nuget-feed",
          url: nuget_url,
          token: "${{NUGET_TEST_TOKEN}}"
        }
      }
    end
    let(:nuget_url) { "https://gitlab.example.com/api/v4/groups/1/-/packages/nuget/index.json" }

    it "sets host from the feed url" do
      expect(parsed_registries).to eq({
        "nuget" => {
          "type" => "nuget_feed",
          "url" => nuget_url,
          "token" => "${{NUGET_TEST_TOKEN}}",
          "host" => "gitlab.example.com"
        }
      })
    end

    context "with an invalid feed url" do
      let(:nuget_url) { "not a url" }

      it "does not set host" do
        expect(parsed_registries["nuget"]).not_to have_key("host")
      end
    end
  end

  context "with Maven OIDC registry" do
    let(:registries) do
      {
        internal: {
          type: "maven-repository",
          url: "https://artifacts.example.com/team/releases",
          "oidc-provider": "internal-artifactory"
        }
      }
    end

    it "preserves the administrator profile selector without adding credentials" do
      expect(parsed_registries).to eq(
        "internal" => {
          "type" => "maven_repository",
          "url" => "https://artifacts.example.com/team/releases",
          "oidc-provider" => "internal-artifactory"
        }
      )
    end

    context "when static credentials are also configured" do
      let(:registries) do
        {
          internal: {
            type: "maven-repository",
            url: "https://artifacts.example.com/team/releases",
            "oidc-provider": "internal-artifactory",
            username: "user",
            password: "${{PASSWORD}}"
          }
        }
      end

      it "rejects the ambiguous authentication configuration instead of dropping the registry" do
        expect { parsed_registries }.to raise_error(Schemas::ValidationError, /schema errors/)
      end
    end

    context "when used with an unsupported registry type" do
      let(:registries) do
        {
          internal: {
            type: "hex-organization",
            organization: "private",
            "oidc-provider": "internal-artifactory"
          }
        }
      end

      it "rejects OIDC authentication instead of dropping the registry" do
        expect { parsed_registries }.to raise_error(Schemas::ValidationError, /schema errors/)
      end
    end
  end

  context "with an npm OIDC registry" do
    let(:registries) do
      { npm: { type: "npm-registry", url: "https://artifacts.example.com/npm", "oidc-provider": "profile" } }
    end

    it "preserves the registry URL for authorization and normalizes proxy credential fields" do
      expect(parsed_registries).to eq(
        "npm" => {
          "type" => "npm_registry", "registry" => "artifacts.example.com/npm",
          "oidc-url" => "https://artifacts.example.com/npm", "oidc-provider" => "profile"
        }
      )
    end

    it "rejects OIDC configuration mixed with static credentials" do
      registries[:npm][:token] = "${{NPM_TOKEN}}"

      expect { parsed_registries }.to raise_error(Schemas::ValidationError, /schema errors/)
    end
  end

  context "with a NuGet OIDC registry" do
    let(:registries) do
      { nuget: { type: "nuget-feed", url: "https://artifacts.example.com/nuget", "oidc-provider": "profile" } }
    end

    it "preserves the registry URL and profile selector" do
      expect(parsed_registries).to eq(
        "nuget" => {
          "type" => "nuget_feed", "url" => "https://artifacts.example.com/nuget", "oidc-provider" => "profile"
        }
      )
    end

    it "rejects OIDC configuration mixed with static credentials" do
      registries[:nuget][:token] = "${{NUGET_TOKEN}}"

      expect { parsed_registries }.to raise_error(Schemas::ValidationError, /schema errors/)
    end
  end

  context "with a RubyGems OIDC registry" do
    let(:registries) do
      { gems: {
        type: "rubygems-server", url: "https://artifacts.example.com/gems",
        "oidc-provider": "profile", "replaces-base": true
      } }
    end

    it "preserves the HTTPS repository path, profile, and replaces-base behavior" do
      expect(parsed_registries).to eq("gems" => {
        "type" => "rubygems_server", "host" => "https://artifacts.example.com/gems",
        "oidc-provider" => "profile", "replaces-base" => true
      })
    end

    %i[token username password].each do |field|
      it "rejects OIDC configuration mixed with static #{field}" do
        registries[:gems][field] = "${{GEMS_SECRET}}"

        expect { parsed_registries }.to raise_error(Schemas::ValidationError, /schema errors/)
      end
    end
  end

  context "with unsupported Hex organization OIDC authentication" do
    let(:registries) do
      { internal: { type: "hex-organization", organization: "private", "oidc-provider": "profile" } }
    end

    it "fails closed instead of dropping the registry or creating anonymous credentials" do
      expect { parsed_registries }.to raise_error(Schemas::ValidationError, /schema errors/)
    end
  end

  {
    "python-index" => {
      "type" => "python_index", "index-url" => "https://artifacts.example.com/private", "replaces-base" => true
    },
    "composer-repository" => {
      "type" => "composer_repository", "registry" => "https://artifacts.example.com/private",
      "replaces-base" => true
    },
    "docker-registry" => {
      "type" => "docker_registry", "registry" => "artifacts.example.com/private", "replaces-base" => true,
      "oidc-url" => "https://artifacts.example.com/private"
    },
    "terraform-registry" => {
      "type" => "terraform_registry", "host" => "artifacts.example.com/private", "replaces-base" => true,
      "oidc-url" => "https://artifacts.example.com/private"
    },
    "git" => {
      "type" => "git_source", "host" => "artifacts.example.com", "replaces-base" => true,
      "oidc-url" => "https://artifacts.example.com/private"
    },
    "hex-repository" => {
      "type" => "hex_repository", "url" => "https://artifacts.example.com/private", "repo" => "private",
      "replaces_base" => true, "public_key_fingerprint" => "${{HEX_FINGERPRINT}}"
    }
  }.each do |type, expected|
    context "with a #{type} OIDC registry" do
      let(:registries) do
        registry = { type: type, url: "https://artifacts.example.com/private", "oidc-provider": "profile",
                     "replaces-base": true }
        if type == "hex-repository"
          registry[:repo] = "private"
          registry[:"public-key-fingerprint"] = "${{HEX_FINGERPRINT}}"
        end
        { internal: registry }
      end

      it "preserves registry options and the profile without manufacturing static credentials" do
        expect(parsed_registries).to eq("internal" => expected.merge("oidc-provider" => "profile"))
      end

      Registries::AUTH_FIELDS.map(&:to_sym).push(:username, :"auth-key").each do |field|
        it "rejects mixed static #{field} and OIDC authentication" do
          registries[:internal][field] = "${{SECRET}}"

          expect { parsed_registries }.to raise_error(Schemas::ValidationError, /schema errors/)
        end
      end
    end
  end

  context "with an incomplete Hex repository OIDC registry" do
    let(:registries) do
      { hex: { type: "hex-repository", url: "https://artifacts.example.com/hex", "oidc-provider": "profile" } }
    end

    it "requires the Hex repository name" do
      expect { parsed_registries }.to raise_error(Schemas::ValidationError, /schema errors/)
    end
  end

  context "with a static Git registry" do
    let(:registries) do
      { git: { type: "git", url: "https://git.example.com/team/project", username: "user", password: "${{PASSWORD}}" } }
    end

    it "preserves the existing static credential normalization" do
      expect(parsed_registries).to eq("git" => {
        "type" => "git_source", "host" => "https://git.example.com/team/project",
        "username" => "user", "password" => "${{PASSWORD}}"
      })
    end
  end
end
