# frozen_string_literal: true

describe AppConfig do
  describe "#internal_api_url" do
    it "returns the configured internal API URL without a trailing slash" do
      with_env("SETTINGS__INTERNAL_API_URL" => "http://localhost:3000/api/internal/") do
        expect(described_class.new.internal_api_url).to eq("http://localhost:3000/api/internal")
      end
    end
  end
end
