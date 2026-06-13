# frozen_string_literal: true

RSpec.describe Gitlab::MergeRequest::Utils::PrMessage do
  subject(:message) do
    described_class.call(change, commit_message_options, vulnerable: vulnerable, production: production)
  end

  let(:change) do
    instance_double(
      Gitlab::MergeRequest::Change,
      commit_message: "Bump rails from 7.0.0 to 7.1.0",
      pr_title: "Bump rails to 7.1.0",
      pr_body: "Updates rails from 7.0.0 to 7.1.0."
    )
  end
  let(:commit_message_options) { { trailers: { "Signed-off-by" => "Dependabot" } } }
  let(:vulnerable) { false }
  let(:production) { true }

  before do
    allow(AppConfig).to receive_messages(standalone?: false, integrated?: true, commands_prefix: "$dependabot")
  end

  it "uses the callback title and body with the command footer" do
    expect(message).to have_attributes(
      pr_name: "Bump rails to 7.1.0",
      pr_message: include("Updates rails from 7.0.0 to 7.1.0.", "Dependabot commands", "$dependabot recreate")
    )
  end

  it "appends configured commit trailers to the callback commit message" do
    expect(message.commit_message).to eq("Bump rails from 7.0.0 to 7.1.0\n\nSigned-off-by: Dependabot")
  end

  context "with security and development commit trailers" do
    let(:commit_message_options) do
      {
        trailers: { "Type" => "dependencies" },
        trailers_security: { "Security" => "true" },
        trailers_development: { "Development" => "true" }
      }
    end

    context "with a vulnerable update" do
      let(:vulnerable) { true }

      it "uses security trailers" do
        expect(message.commit_message).to eq("Bump rails from 7.0.0 to 7.1.0\n\nSecurity: true")
      end
    end

    context "with a development update" do
      let(:production) { false }

      it "uses development trailers" do
        expect(message.commit_message).to eq("Bump rails from 7.0.0 to 7.1.0\n\nDevelopment: true")
      end
    end
  end

  context "without commit message options" do
    let(:commit_message_options) { nil }

    it "keeps the callback commit message" do
      expect(message.commit_message).to eq("Bump rails from 7.0.0 to 7.1.0")
    end
  end

  context "with standalone mode" do
    before do
      allow(AppConfig).to receive(:standalone?).and_return(true)
    end

    it "does not append the command footer" do
      expect(message.pr_message).to eq("Updates rails from 7.0.0 to 7.1.0.")
    end
  end
end
