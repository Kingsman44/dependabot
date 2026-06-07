# frozen_string_literal: true

describe AppConfig do
  describe "#internal_api_url" do
    context "when standalone config is enabled and callback server has a URL" do
      before do
        allow(Updater::CallbackServer).to receive(:current_url).and_return("http://127.0.0.1:1234/api/internal")
      end

      it "returns the callback server URL" do
        with_env("SETTINGS__STANDALONE" => "true") do
          expect(described_class.new.internal_api_url).to eq("http://127.0.0.1:1234/api/internal")
        end
      end
    end
  end
end
