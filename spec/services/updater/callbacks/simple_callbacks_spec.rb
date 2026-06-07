# frozen_string_literal: true

# rubocop:disable RSpec/DescribeClass
describe "updater persistence callbacks", :integration do
  let(:run_store) { Updater::RunStore.new }
  let(:run) { run_store.create_run!(update_job: create(:update_job)) }

  describe "RecordError" do
    subject(:call_callback) { Updater::Callbacks::RecordError.call(run_store: run_store, run: run, payload: payload) }

    let(:payload) { { "error_type" => "git_dependency_file_not_found", "error_details" => { "message" => "missing" } } }

    it "records a failure" do
      call_callback

      expect(run.reload.failures.first.klass).to eq("git_dependency_file_not_found")
    end
  end

  describe "RecordWarning" do
    subject(:call_callback) { Updater::Callbacks::RecordWarning.call(run_store: run_store, run: run, payload: payload) }

    let(:payload) { { "warn_type" => "deprecated", "warn_title" => "Deprecated", "warn_description" => "Use another" } }

    it "records a warning" do
      call_callback

      expect(run.reload.warnings.first.warn_type).to eq("deprecated")
    end
  end

  describe "RecordEcosystemVersions" do
    subject(:call_callback) do
      Updater::Callbacks::RecordEcosystemVersions.call(run_store: run_store, run: run, payload: payload)
    end

    let(:payload) { { "ecosystem_versions" => { "package_manager" => "bundler" } } }

    it "records ecosystem versions" do
      call_callback

      expect(run.reload.ecosystem_versions).to eq("package_manager" => "bundler")
    end
  end

  describe "RecordEcosystemMeta" do
    subject(:call_callback) { Updater::Callbacks::RecordEcosystemMeta.call(run_store: run_store, run: run, payload: payload) }

    let(:payload) { { "manager" => "bundler" } }

    it "records ecosystem metadata" do
      call_callback

      expect(run.reload.ecosystem_meta).to eq("manager" => "bundler")
    end
  end

  describe "RecordCooldownMeta" do
    subject(:call_callback) { Updater::Callbacks::RecordCooldownMeta.call(run_store: run_store, run: run, payload: payload) }

    let(:payload) { { "dependencies" => [] } }

    it "records cooldown metadata" do
      call_callback

      expect(run.reload.cooldown_meta).to eq("dependencies" => [])
    end
  end

  describe "UpdateDependencyList" do
    subject(:call_callback) do
      Updater::Callbacks::UpdateDependencyList.call(run_store: run_store, run: run, payload: payload)
    end

    let(:payload) { { "dependencies" => [{ "name" => "rails" }], "dependency_files" => ["Gemfile"] } }

    it "records dependency files" do
      call_callback

      expect(run.job.reload.dependency_files).to eq(["Gemfile"])
    end
  end

  describe "IncrementMetric" do
    subject(:call_callback) { Updater::Callbacks::IncrementMetric.call(run_store: run_store, run: run, payload: payload) }

    let(:counter) { Class.new { def increment(_tags); end }.new }
    let(:payload) { { "metric" => "updater_callback", "tags" => { "event" => "warning" } } }

    before do
      allow(counter).to receive(:increment)
      allow(Yabeda).to receive(:public_send).with("updater_callback").and_return(counter)
    end

    it "increments a Yabeda metric" do
      call_callback

      expect(counter).to have_received(:increment).with("event" => "warning")
    end
  end
end
# rubocop:enable RSpec/DescribeClass
