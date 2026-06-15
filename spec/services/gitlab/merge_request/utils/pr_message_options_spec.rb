# frozen_string_literal: true

RSpec.describe Gitlab::MergeRequest::Utils::PrMessageOptions do
  subject(:options) do
    described_class.call(
      change: change,
      config_entry: config_entry,
      vulnerable: vulnerable,
      production: production
    )
  end

  let(:change) do
    instance_double(
      Gitlab::MergeRequest::Change,
      commit_message: "Bump rails from 7.0.0 to 7.1.0",
      pr_title: "Bump rails to 7.1.0",
      pr_body: "Updates rails from 7.0.0 to 7.1.0."
    )
  end
  let(:config_entry) { { commit_message_options: commit_message_options } }
  let(:commit_message_options) { { prefix: "dep", trailers: { "Signed-off-by" => "Dependabot" } } }
  let(:github_access_token) { "github-token" }
  let(:vulnerable) { false }
  let(:production) { true }

  before do
    allow(AppConfig).to receive_messages(standalone?: false, integrated?: true, commands_prefix: "$dependabot")
    allow(CredentialsConfig).to receive(:github_access_token).and_return(github_access_token)
  end

  it "returns upstream pull request creator message options" do
    expect(options).to include(
      commit_message_options: { prefix: "dep", trailers: { "Signed-off-by" => "Dependabot" } },
      pr_message_footer: include("Dependabot commands", "$dependabot recreate")
    )
  end

  it "does not build a static message when upstream can build the message" do
    expect(options).not_to have_key(:message)
  end

  context "without a configured GitHub token" do
    let(:github_access_token) { nil }

    it "returns the static callback title, body, footer, and commit trailers" do
      expect(options[:message]).to have_attributes(
        commit_message: "Bump rails from 7.0.0 to 7.1.0\n\nSigned-off-by: Dependabot",
        pr_name: "Bump rails to 7.1.0",
        pr_message: include("Updates rails from 7.0.0 to 7.1.0.", "Dependabot commands")
      )
    end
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
        expect(options[:commit_message_options]).to eq(trailers: { "Security" => "true" })
      end
    end

    context "with a development update" do
      let(:production) { false }

      it "uses development trailers" do
        expect(options[:commit_message_options]).to eq(trailers: { "Development" => "true" })
      end
    end
  end

  context "without commit message options and GitHub token" do
    let(:commit_message_options) { nil }
    let(:github_access_token) { nil }

    it "keeps the callback commit message" do
      expect(options[:message].commit_message).to eq("Bump rails from 7.0.0 to 7.1.0")
    end
  end

  context "with standalone mode and GitHub token" do
    before do
      allow(AppConfig).to receive(:standalone?).and_return(true)
    end

    it "does not append the command footer" do
      expect(options[:pr_message_footer]).to be_nil
    end
  end
end
