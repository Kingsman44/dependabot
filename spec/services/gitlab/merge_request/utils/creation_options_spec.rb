# frozen_string_literal: true

RSpec.describe Gitlab::MergeRequest::Utils::CreationOptions do
  subject(:options) do
    described_class.call(
      project: project,
      config_entry: config_entry,
      files: files,
      auto_mergeable: true,
      vulnerable: vulnerable,
      production: production
    )
  end

  let(:project) { build(:project, forked_from_id: 123) }
  let(:files) { [instance_double(Dependabot::DependencyFile)] }
  let(:vulnerable) { false }
  let(:production) { true }
  let(:config_entry) do
    {
      custom_labels: ["dependency"],
      branch_name_separator: "-",
      branch_name_prefix: "deps",
      branch_name_max_length: 50,
      assignees: ["john_doe"],
      reviewers: ["john_smith"],
      approvers: ["jane_smith"],
      milestone: "0.0.1",
      commit_message_options: { prefix: "dep" },
      author_details: { name: "Dependabot", email: "dependabot@example.com" },
      branch: "main",
      fork: true
    }
  end

  before do
    allow(Gitlab::UserFinder).to receive(:find).with(["john_doe"]).and_return([1])
    allow(Gitlab::UserFinder).to receive(:find).with(["john_smith"]).and_return([2])
    allow(Gitlab::UserFinder).to receive(:find).with(["jane_smith"]).and_return([3])
    allow(Gitlab::MilestoneFinder).to receive(:find).with(project, "0.0.1").and_return(4)
  end

  it "returns upstream pull request creator metadata options" do
    expect(options).to include(
      custom_labels: ["dependency"],
      branch_name_separator: "-",
      branch_name_prefix: "deps",
      branch_name_max_length: 50,
      label_language: true,
      assignees: [1],
      reviewers: { reviewers: [2], approvers: [3] },
      milestone: 4,
      commit_message_options: { prefix: "dep" },
      author_details: { name: "Dependabot", email: "dependabot@example.com" },
      provider_metadata: { target_project_id: 123 }
    )
  end

  context "with security and development commit trailers" do
    let(:config_entry) do
      super().merge(
        commit_message_options: {
          prefix: "dep",
          trailers_security: { "Security" => "true" },
          trailers_development: { "Development" => "true" }
        }
      )
    end

    context "with a vulnerable update" do
      let(:vulnerable) { true }

      it "uses security trailers" do
        expect(options[:commit_message_options]).to eq(prefix: "dep", trailers: { "Security" => "true" })
      end
    end

    context "with a development update" do
      let(:production) { false }

      it "uses development trailers" do
        expect(options[:commit_message_options]).to eq(prefix: "dep", trailers: { "Development" => "true" })
      end
    end
  end

  context "with CODEOWNERS reviewers and approvers" do
    let(:config_entry) { super().merge(reviewers: "codeowners", approvers: "codeowners") }
    let(:codeowners) { Gitlab::Codeowners::Resolver::Result.new(users: [7], groups: [8]) }

    before do
      allow(Gitlab::Codeowners::Resolver).to receive(:call)
        .with(updated_files: files, project: project, branch: "main")
        .and_return(codeowners)
    end

    it "uses users as reviewers and users plus groups as approvers" do
      expect(options[:reviewers]).to eq(reviewers: [7], approvers: [7], group_approvers: [8])
    end
  end
end
