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
end
