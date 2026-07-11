# frozen_string_literal: true

# rubocop:disable RSpec/DescribeClass
describe "updater persistence callbacks", :integration do
  let(:run) { create(:update_run, :running, job: create(:update_job)) }

  describe "RecordError" do
    subject(:call_callback) { Update::Callbacks::RecordError.call(run: run, payload: payload) }

    let(:payload) { { "error_type" => "git_dependency_file_not_found", "error_details" => { "message" => "missing" } } }

    it "records a failure" do
      call_callback

      expect(run.reload.failures.first).to have_attributes(
        error_type: "git_dependency_file_not_found",
        klass: Update::Failure::UNKNOWN_ERROR_KLASS,
        raw_details: JSON.pretty_generate(message: "missing")
      )
    end
  end

  describe "RecordWarning" do
    subject(:call_callback) { Update::Callbacks::RecordWarning.call(run: run, payload: payload) }

    let(:payload) { { "warn_type" => "deprecated", "warn_title" => "Deprecated", "warn_description" => "Use another" } }

    it "records a warning" do
      call_callback

      expect(run.reload.warnings.first.warn_type).to eq("deprecated")
    end
  end

  describe "RecordEcosystemVersions" do
    subject(:call_callback) do
      Update::Callbacks::RecordEcosystemVersions.call(run: run, payload: payload)
    end

    let(:payload) { { "ecosystem_versions" => { "package_manager" => "bundler" } } }

    it "records ecosystem versions" do
      call_callback

      expect(run.reload.ecosystem_versions).to eq("package_manager" => "bundler")
    end
  end

  describe "RecordEcosystemMeta" do
    subject(:call_callback) { Update::Callbacks::RecordEcosystemMeta.call(run: run, payload: payload) }

    let(:payload) { { "manager" => "bundler" } }

    it "records ecosystem metadata" do
      call_callback

      expect(run.reload.ecosystem_meta).to eq("manager" => "bundler")
    end
  end

  describe "RecordCooldownMeta" do
    subject(:call_callback) { Update::Callbacks::RecordCooldownMeta.call(run: run, payload: payload) }

    let(:payload) { { "dependencies" => [] } }

    it "records cooldown metadata" do
      call_callback

      expect(run.reload.cooldown_meta).to eq("dependencies" => [])
    end
  end

  describe "UpdateDependencyList" do
    subject(:call_callback) do
      Update::Callbacks::UpdateDependencyList.call(run: run, payload: payload)
    end

    let(:payload) { { "dependencies" => [{ "name" => "rails" }], "dependency_files" => ["Gemfile"] } }

    it "records dependencies and dependency files", :aggregate_failures do
      call_callback

      expect(run.job.reload.dependencies).to eq([{ "name" => "rails" }])
      expect(run.job.dependency_files).to eq(["Gemfile"])
    end
  end

  describe "IncrementMetric" do
    subject(:call_callback) { Update::Callbacks::IncrementMetric.call(run: run, payload: payload) }

    let(:counter) { Class.new { def increment(_tags); end }.new }
    let(:payload) { { "metric" => "updater_callback", "tags" => { "event" => "warning" } } }

    before do
      allow(counter).to receive(:increment)
      allow(Yabeda).to receive(:metrics).and_return("updater_callback" => counter)
    end

    it "increments a Yabeda metric" do
      call_callback

      expect(counter).to have_received(:increment).with("event" => "warning")
    end

    context "when metric is not registered" do
      before do
        allow(Yabeda).to receive(:metrics).and_return({})
      end

      it "skips incrementing" do
        expect { call_callback }.not_to raise_error
      end
    end
  end
end
# rubocop:enable RSpec/DescribeClass
