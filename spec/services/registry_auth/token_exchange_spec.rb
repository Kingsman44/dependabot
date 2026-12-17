# frozen_string_literal: true

describe RegistryAuth::TokenExchange do
  subject(:exchange) { described_class.call(profile: profile, subject_token: "workload-assertion") }

  let(:profile) { { "jfrog_url" => "https://artifacts.example.com", "provider_name" => "dependabot" } }
  let(:response) { RegistryAuth::ExchangeResponse.new(access_token: "opaque-token", expires_in: 3600) }

  before do
    allow(RegistryAuth::JfrogExchange).to receive(:call).and_return(response)
  end

  it "defaults existing profiles to the JFrog provider" do
    expect(exchange).to eq(response)
    expect(RegistryAuth::JfrogExchange).to have_received(:call).with(
      profile: profile, subject_token: "workload-assertion"
    )
  end

  context "with another registered provider" do
    let(:profile) { { "provider" => "example", "audience" => "registry" } }
    let(:provider) { class_double(RegistryAuth::JfrogExchange, call: response) }

    before { stub_const("RegistryAuth::TokenExchange::PROVIDERS", { "example" => provider }) }

    it "dispatches without knowing the provider-specific request format" do
      expect(exchange).to eq(response)
      expect(provider).to have_received(:call).with(profile: profile, subject_token: "workload-assertion")
      expect(RegistryAuth::JfrogExchange).not_to have_received(:call)
    end
  end

  it "redacts the assertion when inspected" do
    service = described_class.new(profile: profile, subject_token: "workload-assertion")

    expect(service.inspect).not_to include("workload-assertion")
  end
end
