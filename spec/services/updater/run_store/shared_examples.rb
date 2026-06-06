# frozen_string_literal: true

RSpec.shared_examples "updater run store" do
  describe "run lifecycle and token verification" do
    subject(:run) do
      store.create_run!(
        update_job: update_job,
        dependency_names: %w[rails rack],
        dependency_group_to_refresh: "production-minor-patch",
        ignore_rules: true,
        security_updates_only: false
      )
    end

    let(:token) { Updater::JobTokenIssuer.call(run_store: store, run: run) }

    it "creates, finds, verifies, finalizes, and rejects finalized tokens", :aggregate_failures do
      expect(store.find(run.id)).to be_present
      expect(run.dependency_names).to eq(%w[rails rack])
      expect(run.dependency_group_to_refresh).to eq("production-minor-patch")
      expect(run.ignore_rules).to be(true)
      expect(store.verify_token(run, token)).to be(true)

      store.finalize_run!(run, base_commit_sha: "abc123", status: Update::Run::SUCCESS)

      expect(store.find(run.id).status).to eq(Update::Run::SUCCESS)
      expect(store.verify_token(store.find(run.id), token)).to be(false)
    end
  end

  describe "recording callback metadata" do
    subject(:run) { store.create_run!(update_job: update_job) }

    before do
      store.record_failure(run, error_type: "git_dependency_file_not_found", error_details: { "message" => "missing" })
      store.record_warning(run, warn_type: "deprecated", warn_title: "Deprecated", warn_description: "Use another")
      store.record_ecosystem_versions(run, { "package-manager" => "bundler" })
      store.record_ecosystem_meta(run, { "manager" => "bundler" })
      store.record_cooldown_meta(run, { "dependencies" => [] })
      store.record_dependency_list(run, dependencies: [{ "name" => "rails" }], dependency_files: ["Gemfile"])
      store.record_pull_request(run, merge_request)
    end

    it "records errors, warnings, metadata, dependency files, and merge requests", :aggregate_failures do
      found = store.find(run.id)

      expect(found.failures.size).to eq(1)
      expect(found.warnings.size).to eq(1)
      expect(found.ecosystem_versions).to include("package-manager" => "bundler")
      expect(found.ecosystem_meta).to include("manager" => "bundler")
      expect(found.cooldown_meta).to include("dependencies" => [])
      expect(found.job.dependency_files).to eq(["Gemfile"])
      expect(found.merge_requests).to include(merge_request)
    end
  end
end
