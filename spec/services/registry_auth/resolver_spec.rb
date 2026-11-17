# frozen_string_literal: true

describe RegistryAuth::Resolver do
  subject(:resolution) { described_class.call(project_name: project_name, registries: registries) }

  let(:project_name) { "group/project" }
  let(:profile_name) { "internal-artifactory" }
  let(:profile) do
    {
      "jfrog_url" => "https://artifacts.example.com",
      "provider_name" => "dependabot",
      "service_account_token_file" => "/var/run/secrets/jfrog/token",
      "allowed_projects" => ["group/project"],
      "allowed_registry_urls" => ["https://artifacts.example.com/team/releases"],
      "max_token_lifetime_seconds" => 3600,
      "safety_margin_seconds" => 60
    }
  end
  let(:registries) do
    {
      "internal" => {
        "type" => "maven_repository",
        "url" => "https://artifacts.example.com/team/releases",
        "oidc-provider" => profile_name
      }
    }
  end
  let(:exchange_response_attributes) do
    { access_token: "opaque-secret-token", expires_in: 3600, username: "jfrog-user" }
  end
  let(:exchange_response) { RegistryAuth::ExchangeResponse.new(**exchange_response_attributes) }

  before do
    allow(UpdaterConfig).to receive_messages(
      registry_auth_profiles: { profile_name => profile },
      updater_container_run_timeout: 2700,
      updater_container_startup_timeout: 180
    )
    allow(RegistryAuth::FileTokenSource).to receive(:call).and_return("workload-assertion")
    allow(RegistryAuth::JfrogExchange).to receive(:call).and_return(exchange_response)
    allow(Process).to receive(:clock_gettime).with(Process::CLOCK_MONOTONIC).and_return(100.0, 100.5)
  end

  it "resolves normal Maven credentials with a bounded execution deadline" do
    expect(resolution.credentials).to eq(
      "internal" => { "username" => "jfrog-user", "password" => "opaque-secret-token" }
    )
    expect(resolution.deadline_monotonic).to eq(3640)
    expect(resolution.inspect).not_to include("opaque-secret-token")
  end

  context "with a generic assertion file" do
    let(:profile) do
      super().except("service_account_token_file").merge(
        "provider" => "jfrog", "token_file" => "/run/identity/assertion"
      )
    end

    it "uses the file source and selected provider without depending on Kubernetes" do
      resolution

      expect(RegistryAuth::FileTokenSource).to have_received(:call).with(path: "/run/identity/assertion")
      expect(RegistryAuth::JfrogExchange).to have_received(:call).with(
        profile: profile, subject_token: "workload-assertion"
      )
    end
  end

  context "with a legacy service-account token file setting" do
    it "preserves the existing token file configuration" do
      resolution

      expect(RegistryAuth::FileTokenSource).to have_received(:call).with(path: "/var/run/secrets/jfrog/token")
    end
  end

  context "with conflicting token file settings" do
    let(:profile) { super().merge("token_file" => "/run/identity/assertion") }

    it "rejects ambiguity before reading an assertion" do
      expect { resolution }.to raise_error(RegistryAuth::ConfigurationError, /must not configure both/)
      expect(RegistryAuth::FileTokenSource).not_to have_received(:call)
    end
  end

  context "with a relative assertion file path" do
    let(:profile) { super().except("service_account_token_file").merge("token_file" => "identity/assertion") }

    it "rejects the source before reading an assertion" do
      expect { resolution }.to raise_error(RegistryAuth::ConfigurationError, /token file path must be absolute/)
      expect(RegistryAuth::FileTokenSource).not_to have_received(:call)
    end
  end

  context "with another registered provider" do
    let(:profile) do
      super().except(*RegistryAuth::JfrogExchange::PROFILE_KEYS).merge(
        "provider" => "example", "audience" => "registry"
      )
    end

    before do
      stub_const("RegistryAuth::ExampleExchange", Class.new(RegistryAuth::JfrogExchange))
      stub_const("RegistryAuth::ExampleExchange::PROFILE_KEYS", %w[audience])
      stub_const("RegistryAuth::ExampleExchange::REQUIRED_PROFILE_KEYS", %w[audience])
      stub_const("RegistryAuth::TokenExchange::PROVIDERS", { "example" => RegistryAuth::ExampleExchange })
      allow(RegistryAuth::ExampleExchange).to receive(:validate_profile!)
      allow(RegistryAuth::ExampleExchange).to receive(:call).and_return(exchange_response)
    end

    it "uses provider-owned settings without requiring JFrog configuration" do
      expect(resolution.credentials.dig("internal", "password")).to eq("opaque-secret-token")
      expect(RegistryAuth::ExampleExchange).to have_received(:validate_profile!).with(profile)
      expect(RegistryAuth::ExampleExchange).to have_received(:call).with(
        profile: profile, subject_token: "workload-assertion"
      )
    end
  end

  context "with an unknown exchange provider" do
    let(:profile) { super().merge("provider" => "unsupported") }

    it "rejects the provider before reading or exchanging an assertion" do
      expect { resolution }.to raise_error(RegistryAuth::ConfigurationError, /unsupported token-exchange provider/)
      expect(RegistryAuth::FileTokenSource).not_to have_received(:call)
      expect(RegistryAuth::JfrogExchange).not_to have_received(:call)
    end
  end

  context "with an invalid JFrog endpoint" do
    let(:profile) { super().merge("jfrog_url" => "http://artifacts.example.com") }

    it "rejects provider configuration before reading an assertion" do
      expect { resolution }.to raise_error(RegistryAuth::ConfigurationError, /trusted HTTPS JFrog URL/)
      expect(RegistryAuth::FileTokenSource).not_to have_received(:call)
    end
  end

  context "when the registry path only resembles the authorized prefix" do
    before do
      registries["internal"]["url"] = "https://artifacts.example.com/team/releases-evil"
    end

    it "refuses authorization before exchanging a token" do
      expect { resolution }.to raise_error(RegistryAuth::AuthorizationError)
      expect(RegistryAuth::JfrogExchange).not_to have_received(:call)
    end
  end

  context "when the project is not allowlisted" do
    let(:project_name) { "group/unauthorized" }

    it "refuses authorization before exchanging a token" do
      expect { resolution }.to raise_error(RegistryAuth::AuthorizationError)
      expect(RegistryAuth::JfrogExchange).not_to have_received(:call)
    end
  end

  %w[hex-organization].each do |type|
    context "when the profile permits unsupported #{type} authentication" do
      let(:profile) { super().merge("allowed_registry_types" => [type]) }

      it "rejects the profile before exchanging a token" do
        expect { resolution }.to raise_error(
          RegistryAuth::ConfigurationError, "Registry auth profile '#{profile_name}' has invalid allowed registry types"
        )
        expect(RegistryAuth::JfrogExchange).not_to have_received(:call)
      end
    end
  end

  context "when JFrog omits username and no administrator fallback is configured" do
    let(:exchange_response_attributes) { super().merge(username: nil) }

    it "rejects the lease without decoding access-token claims" do
      expect { resolution }.to raise_error(RegistryAuth::ExchangeError, /username/)
    end
  end

  context "when the lease cannot cover the required run" do
    let(:exchange_response_attributes) do
      { access_token: "opaque-secret-token", expires_in: 2939, username: "jfrog-user" }
    end

    it "fails before creating proxy credentials" do
      expect { resolution }.to raise_error(RegistryAuth::LeaseError, /too short/)
    end
  end

  context "when JFrog omits username" do
    let(:profile) { super().merge("username" => "configured-jfrog-user") }
    let(:exchange_response_attributes) { super().merge(username: nil) }

    it "uses only the administrator-configured username fallback" do
      expect(resolution.credentials.dig("internal", "username")).to eq("configured-jfrog-user")
    end
  end

  context "with an npm registry" do
    let(:profile) { super().merge("allowed_registry_types" => ["npm-registry"]) }
    let(:registries) do
      { "internal" => {
        "type" => "npm_registry", "registry" => "artifacts.example.com/team/releases",
        "oidc-url" => "https://artifacts.example.com/team/releases", "oidc-provider" => profile_name
      } }
    end
    let(:exchange_response_attributes) { super().merge(username: nil) }

    it "uses a bearer token without requiring a username" do
      expect(resolution.credentials).to eq("internal" => { "token" => "opaque-secret-token" })
    end

    context "without explicit administrator approval for npm" do
      let(:profile) { super().except("allowed_registry_types") }

      it "rejects the registry before exchanging a token" do
        expect { resolution }.to raise_error(RegistryAuth::AuthorizationError)
        expect(RegistryAuth::JfrogExchange).not_to have_received(:call)
      end
    end

    context "when the proxy registry differs from the authorized URL" do
      before { registries["internal"]["registry"] = "attacker.example.com" }

      it "rejects the registry before exchanging a token" do
        expect { resolution }.to raise_error(RegistryAuth::AuthorizationError)
        expect(RegistryAuth::JfrogExchange).not_to have_received(:call)
      end
    end

    context "when the registry uses a different port" do
      before do
        registries["internal"]["registry"] = "artifacts.example.com:8443/team/releases"
        registries["internal"]["oidc-url"] = "https://artifacts.example.com:8443/team/releases"
      end

      it "rejects the registry before exchanging a token" do
        expect { resolution }.to raise_error(RegistryAuth::AuthorizationError)
        expect(RegistryAuth::JfrogExchange).not_to have_received(:call)
      end
    end

    context "when the registry is the public npm host with a proxy host alias" do
      let(:profile) { super().merge("allowed_registry_urls" => ["https://registry.npmjs.org"]) }

      before do
        registries["internal"]["registry"] = "registry.npmjs.org"
        registries["internal"]["oidc-url"] = "https://registry.npmjs.org"
      end

      it "rejects the registry before exchanging a token" do
        expect { resolution }.to raise_error(RegistryAuth::AuthorizationError)
        expect(RegistryAuth::JfrogExchange).not_to have_received(:call)
      end
    end
  end

  context "with a NuGet registry" do
    let(:profile) { super().merge("allowed_registry_types" => ["nuget-feed"]) }
    let(:registries) do
      { "internal" => {
        "type" => "nuget_feed", "url" => "https://artifacts.example.com/team/releases",
        "oidc-provider" => profile_name
      } }
    end

    it "uses username and password credentials" do
      expect(resolution.credentials).to eq(
        "internal" => { "username" => "jfrog-user", "password" => "opaque-secret-token" }
      )
    end

    context "without an exchange or administrator username" do
      let(:exchange_response_attributes) { super().merge(username: nil) }

      it "rejects the credential" do
        expect { resolution }.to raise_error(RegistryAuth::ExchangeError, /username/)
      end
    end
  end

  context "with Maven, npm, and RubyGems registries sharing a profile" do
    let(:profile) { super().merge("allowed_registry_types" => %w[maven-repository npm-registry rubygems-server]) }

    before do
      registries["npm"] = {
        "type" => "npm_registry", "registry" => "artifacts.example.com/team/releases/npm",
        "oidc-url" => "https://artifacts.example.com/team/releases/npm", "oidc-provider" => profile_name
      }
      registries["gems"] = {
        "type" => "rubygems_server", "host" => "https://artifacts.example.com/team/releases/gems",
        "oidc-provider" => profile_name
      }
    end

    it "exchanges once and adapts the lease to each registry" do
      expect(resolution.credentials).to eq(
        "internal" => { "username" => "jfrog-user", "password" => "opaque-secret-token" },
        "npm" => { "token" => "opaque-secret-token" },
        "gems" => { "token" => "jfrog-user:opaque-secret-token" }
      )
      expect(RegistryAuth::JfrogExchange).to have_received(:call).once
    end
  end

  {
    "python-index" => { "token" => "jfrog-user:opaque-secret-token" },
    "composer-repository" => { "username" => "jfrog-user", "password" => "opaque-secret-token" },
    "docker-registry" => { "username" => "jfrog-user", "password" => "opaque-secret-token" },
    "terraform-registry" => {
      "token" => "opaque-secret-token", "url" => "https://artifacts.example.com/team/releases"
    },
    "git" => { "username" => "jfrog-user", "password" => "opaque-secret-token" },
    "hex-repository" => { "auth-key" => "opaque-secret-token" }
  }.each do |type, expected|
    context "with a #{type} registry" do
      let(:profile) { super().merge("allowed_registry_types" => [type]) }
      let(:registries) do
        registry = { type: type, url: "https://artifacts.example.com/team/releases", "oidc-provider": profile_name }
        registry[:repo] = "private" if type == "hex-repository"
        Dependabot::Options::Registries.new(internal: registry).transform
      end

      it "resolves the proxy authentication contract without opting into strict scope" do
        expect(resolution.credentials).to eq("internal" => expected)
        expect(resolution.deadline_monotonic).to eq(3640)
      end

      it "serializes resolved secrets only into full credentials and removes internal fields" do
        model = Registries.new(registries)
        full = model.select_names("*", metadata: false, resolved_auth: resolution.credentials).first.to_h
        expect(full).to include(expected)
        expect(full.keys).not_to include("oidc-provider", "oidc-url", "strict-scope")
        expect(model.select_names("*").first.to_h.to_json).not_to include("opaque-secret-token")
      end

      context "without explicit administrator approval" do
        let(:profile) { super().except("allowed_registry_types") }

        it "rejects the registry before exchanging a token" do
          expect { resolution }.to raise_error(RegistryAuth::AuthorizationError)
          expect(RegistryAuth::JfrogExchange).not_to have_received(:call)
        end
      end

      context "without a returned or administrator-provided username" do
        let(:exchange_response_attributes) { super().merge(username: nil) }

        if %w[terraform-registry hex-repository].include?(type)
          it "uses the access token without a username" do
            expect(resolution.credentials).to eq("internal" => expected)
          end
        else
          it "rejects unusable authentication" do
            expect { resolution }.to raise_error(RegistryAuth::ExchangeError, /username/)
          end
        end
      end

      context "when the configured registry URL is outside the administrator allowlist" do
        let(:profile) { super().merge("allowed_registry_urls" => ["https://artifacts.example.com/other"]) }

        it "rejects the registry before exchanging a token" do
          expect { resolution }.to raise_error(RegistryAuth::AuthorizationError)
          expect(RegistryAuth::JfrogExchange).not_to have_received(:call)
        end
      end

      if type == "python-index"
        context "when the username contains a colon" do
          let(:exchange_response_attributes) { super().merge(username: "invalid:user") }

          it "rejects an ambiguous username and token encoding" do
            expect { resolution }.to raise_error(RegistryAuth::ExchangeError, /cannot contain/)
          end
        end
      end
    end
  end

  %w[docker-registry terraform-registry git].each do |type|
    context "when the #{type} normalized destination does not match its original URL" do
      let(:profile) { super().merge("allowed_registry_types" => [type]) }
      let(:registries) do
        Dependabot::Options::Registries.new(internal: {
          type: type, url: "https://artifacts.example.com/team/releases", "oidc-provider": profile_name
        }).transform
      end

      it "rejects tampered credential metadata before exchanging a token" do
        field = type == "docker-registry" ? "registry" : "host"
        registries["internal"][field] = "attacker.example.com"
        expect { resolution }.to raise_error(RegistryAuth::AuthorizationError)
        expect(RegistryAuth::JfrogExchange).not_to have_received(:call)
      end
    end
  end

  context "with a RubyGems registry" do
    let(:profile) { super().merge("allowed_registry_types" => ["rubygems-server"]) }
    let(:registries) do
      { "internal" => {
        "type" => "rubygems_server", "host" => "https://artifacts.example.com/team/releases",
        "oidc-provider" => profile_name
      } }
    end

    it "uses the proxy's username and password token format with the shared lease deadline" do
      expect(resolution.credentials).to eq("internal" => { "token" => "jfrog-user:opaque-secret-token" })
      expect(resolution.deadline_monotonic).to eq(3640)
      expect(resolution.inspect).not_to include("opaque-secret-token")
    end

    context "without explicit administrator approval" do
      let(:profile) { super().except("allowed_registry_types") }

      it "rejects the registry before exchanging a token" do
        expect { resolution }.to raise_error(RegistryAuth::AuthorizationError)
        expect(RegistryAuth::JfrogExchange).not_to have_received(:call)
      end
    end

    context "without an exchange or administrator username" do
      let(:exchange_response_attributes) { super().merge(username: nil) }

      it "requires a username" do
        expect { resolution }.to raise_error(RegistryAuth::ExchangeError, /username/)
      end

      context "with an administrator username" do
        let(:profile) { super().merge("username" => "configured-user") }

        it "uses the administrator fallback" do
          expect(resolution.credentials).to eq("internal" => { "token" => "configured-user:opaque-secret-token" })
        end
      end
    end

    context "when the username contains the token separator" do
      let(:exchange_response_attributes) { super().merge(username: "invalid:user") }

      it "rejects ambiguous authentication" do
        expect { resolution }.to raise_error(RegistryAuth::ExchangeError, /cannot contain/)
      end
    end

    context "when the access token contains a colon" do
      let(:exchange_response_attributes) { super().merge(access_token: "opaque:secret") }

      it "preserves the access token as the password portion" do
        expect(resolution.credentials).to eq("internal" => { "token" => "jfrog-user:opaque:secret" })
      end
    end

    [
      "https://artifacts.example.com/team/releases-evil",
      "https://artifacts.example.com:8443/team/releases",
      "https://attacker.example.com/team/releases",
      "https://artifacts.example.com/team/releases/%2e%2e/other",
      "http://artifacts.example.com/team/releases"
    ].each do |url|
      context "with an unauthorized URL #{url}" do
        before { registries["internal"]["host"] = url }

        it "rejects the registry before exchanging a token" do
          expect { resolution }.to raise_error(RegistryAuth::AuthorizationError)
          expect(RegistryAuth::JfrogExchange).not_to have_received(:call)
        end
      end
    end
  end
end
