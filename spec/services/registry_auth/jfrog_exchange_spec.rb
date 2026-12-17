# frozen_string_literal: true

describe RegistryAuth::JfrogExchange do
  subject(:exchange) do
    described_class.call(profile: profile, subject_token: "workload-assertion")
  end

  let(:profile) do
    {
      "jfrog_url" => "https://artifacts.example.com", "provider_name" => "dependabot",
      "identity_mapping_name" => identity_mapping_name
    }
  end
  let(:identity_mapping_name) { "team-mapping" }
  let(:http) { instance_double(Net::HTTP, request: response) }
  let(:response) do
    Net::HTTPOK.new("1.1", "200", "OK").tap do |result|
      allow(result).to receive(:body).and_return(
        '{"access_token":"opaque-token","expires_in":3600,"username":"jfrog-user"}'
      )
    end
  end

  before do
    allow(Net::HTTP).to receive(:start).and_yield(http)
  end

  it "uses JFrog's token-exchange request and returns the lease fields" do
    expect(exchange).to have_attributes(access_token: "opaque-token", expires_in: 3600, username: "jfrog-user")
    expect(http).to have_received(:request) do |request|
      expect(request.path).to eq("/access/api/v1/oidc/token")
      expect(JSON.parse(request.body)).to include(
        "grant_type" => "urn:ietf:params:oauth:grant-type:token-exchange",
        "subject_token_type" => "urn:ietf:params:oauth:token-type:id_token",
        "subject_token" => "workload-assertion",
        "provider_name" => "dependabot",
        "identity_mapping_name" => "team-mapping"
      )
    end
  end

  it "redacts the response in inspection" do
    expect(exchange.inspect).not_to include("opaque-token")
  end

  context "without an identity mapping" do
    let(:identity_mapping_name) { nil }

    it "omits the optional mapping field" do
      exchange
      expect(http).to have_received(:request) do |request|
        expect(JSON.parse(request.body)).not_to have_key("identity_mapping_name")
      end
    end
  end

  context "when the exchange fails" do
    let(:response) do
      Net::HTTPBadRequest.new("1.1", "400", "Bad Request").tap do |result|
        allow(result).to receive(:body).and_return('{"access_token":"must-not-be-logged"}')
      end
    end

    it "does not include the provider response body in the error" do
      expect { exchange }.to raise_error(RegistryAuth::ExchangeError) do |error|
        expect(error.message).not_to include("must-not-be-logged")
      end
    end

    context "when the response lifetime is not numeric" do
      let(:response) do
        Net::HTTPOK.new("1.1", "200", "OK").tap do |result|
          allow(result).to receive(:body).and_return('{"access_token":"opaque-token","expires_in":"unknown"}')
        end
      end

      it "rejects the response" do
        expect { exchange }.to raise_error(RegistryAuth::ExchangeError, /lifetime/)
      end
    end
  end
end
