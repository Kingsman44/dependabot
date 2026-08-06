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

    let(:fail_on_merge_request_limit_reached) { true }
    let(:payload) do
      { "warn_type" => "deprecated", "warn_title" => "Deprecated", "warn_description" => "Use another" }
    end

    before do
      allow(run.job).to receive(:config_entry).and_return(
        fail_on_merge_request_limit_reached: fail_on_merge_request_limit_reached
      )
    end

    it "records an unrelated warning", :aggregate_failures do
      call_callback

      expect(run.reload.warnings.first.warn_type).to eq("deprecated")
      expect(run.failures).to be_empty
    end

    context "when the open merge request limit is reached" do
      let(:payload) do
        {
          "warn_type" => "open_pull_request_limit_reached",
          "warn_title" => "Merge request limit reached",
          "warn_description" => "Open merge request limit reached"
        }
      end

      it "records a failure", :aggregate_failures do
        call_callback

        expect(run.reload.failures.first).to have_attributes(
          error_type: "open_pull_request_limit_reached",
          klass: Gitlab::MergeRequest::LimitReached.name,
          message: "Open merge request limit reached"
        )
        expect(run.warnings).to be_empty
      end

      context "when failure is disabled" do
        let(:fail_on_merge_request_limit_reached) { false }

        it "records a warning", :aggregate_failures do
          call_callback

          expect(run.reload.warnings.first).to have_attributes(
            warn_type: "open_pull_request_limit_reached",
            warn_title: "Merge request limit reached",
            warn_description: "Open merge request limit reached"
          )
          expect(run.failures).to be_empty
        end
      end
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
