# frozen_string_literal: true

describe Gitlab::MergeRequest::Change do
  subject(:change) { described_class.new(payload: payload, run: run) }

  let(:run) { build(:update_run, dependency_group_to_refresh: dependency_group_to_refresh) }
  let(:dependency_group_to_refresh) { nil }
  let(:payload) { normalized_payload(fixture_name) }
  let(:fixture_path) { Rails.root.join("spec/fixtures/updater/callbacks/#{fixture_name}.json") }
  let(:fixture_name) { "create_pull_request" }
  let(:normalizer) { Object.new.extend(Internal::Helpers::PayloadNormalizer) }

  it "exposes create payload fields", :aggregate_failures do
    expect(change.dependencies.first).to include("name" => "rails", "version" => "7.1.0")
    expect(change.updated_dependency_files.first).to include("name" => "Gemfile")
    expect(change.base_commit_sha).to eq("base-sha")
    expect(change.commit_message).to eq("Bump rails from 7.0.0 to 7.1.0")
  end

  it "derives single dependency metadata", :aggregate_failures do
    expect(change.dependency_names).to eq(["rails"])
    expect(change.main_dependency).to eq("rails")
    expect(change.previous_versions).to eq("7.0.0")
    expect(change.current_versions).to eq("7.1.0")
  end

  describe "#changed_directories" do
    let(:payload) do
      {
        "dependencies" => [{ "name" => "rails", "directory" => "/ignored" }],
        "updated_dependency_files" => updated_files
      }
    end
    let(:updated_files) do
      [
        { "name" => "Gemfile.lock", "directory" => "/api" },
        { "name" => "Gemfile", "directory" => "/api" },
        { "name" => "Gemfile.lock", "directory" => "/web" }
      ]
    end

    it "extracts unique directories only from updated files" do
      expect(change.changed_directories).to eq(["/api", "/web"])
    end

    context "without updated-file directories" do
      let(:updated_files) { [] }

      it "raises a specific callback error" do
        expect { change.changed_directories }.to raise_error(
          Gitlab::MergeRequest::MissingChangedDirectoriesError,
          "Updater change did not provide updated-file directories"
        )
      end
    end
  end

  context "with grouped create payload" do
    let(:fixture_name) { "grouped_create_pull_request" }

    it "uses dependency group as the main dependency", :aggregate_failures do
      expect(change.grouped?).to be(true)
      expect(change.dependency_group_name).to eq("production-minor-patch")
      expect(change.main_dependency).to eq("production-minor-patch")
      expect(change.dependency_names).to eq(%w[rails rack])
    end
  end

  context "with grouped update payload without dependency group" do
    let(:fixture_name) { "grouped_update_pull_request" }
    let(:dependency_group_to_refresh) { "production-minor-patch" }

    it "uses the run dependency group and leaves versions unset", :aggregate_failures do
      expect(change.dependency_group_name).to eq("production-minor-patch")
      expect(change.previous_versions).to be_nil
      expect(change.current_versions).to be_nil
    end
  end

  context "with NuGet grouped update payload" do
    let(:fixture_name) { "nuget_grouped_update_pull_request" }

    it "uses dependency group from payload", :aggregate_failures do
      expect(change.dependency_group_name).to eq("nuget-production")
      expect(change.dependency_names).to eq(["Microsoft.Extensions.Logging", "Newtonsoft.Json"])
    end
  end

  context "with close payload" do
    let(:fixture_name) { "close_pull_request" }

    it "exposes close metadata", :aggregate_failures do
      expect(change.dependency_names).to eq(["rails"])
      expect(change.reason).to eq("dependency_removed")
    end
  end

  context "with unnormalized payload" do
    let(:payload) { JSON.parse(fixture_path.read).fetch("data") }

    it "does not read kebab-case callback keys" do
      expect(change.base_commit_sha).to be_nil
    end
  end

  def normalized_payload(fixture_name)
    path = Rails.root.join("spec/fixtures/updater/callbacks/#{fixture_name}.json")
    normalizer.deep_kebab_to_snake(JSON.parse(path.read).fetch("data"))
  end
end
