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
    it "defaults to true" do
      expect(config.credential_proxy_enabled).to be(true)
    end

    context "when disabled via environment variable" do
      let(:env) { super().merge("SETTINGS__CREDENTIAL_PROXY_ENABLED" => "false") }

      it "returns false" do
        expect(config.credential_proxy_enabled).to be(false)
      end
    end
  end

  describe "#credential_proxy_enabled?" do
    it "returns true by default" do
      expect(config.credential_proxy_enabled?).to be(true)
    end

    context "when credential proxy is disabled" do
      let(:env) { super().merge("SETTINGS__CREDENTIAL_PROXY_ENABLED" => "false") }

      it "returns false" do
        expect(config.credential_proxy_enabled?).to be(false)
      end
    end
  end
end
