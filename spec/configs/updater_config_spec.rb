# frozen_string_literal: true

describe UpdaterConfig do
  subject(:config) { described_class.new }

  let(:env) do
    { "SETTINGS__DEPLOY_MODE" => "compose" }
  end

  around do |example|
    with_env(env) { example.run }
  end

  describe "#credential_proxy_enabled" do
    it "defaults to false" do
      expect(config.credential_proxy_enabled).to be(false)
    end

    context "when set via environment variable" do
      let(:env) { super().merge("SETTINGS__CREDENTIAL_PROXY_ENABLED" => "true") }

      it "returns true" do
        expect(config.credential_proxy_enabled).to be(true)
      end
    end
  end

  describe "#credential_proxy_enabled?" do
    it "returns false by default" do
      expect(config.credential_proxy_enabled?).to be(false)
    end

    context "when credential proxy is enabled" do
      let(:env) { super().merge("SETTINGS__CREDENTIAL_PROXY_ENABLED" => "true") }

      it "returns true" do
        expect(config.credential_proxy_enabled?).to be(true)
      end
    end
  end
end
