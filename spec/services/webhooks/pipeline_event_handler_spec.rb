# frozen_string_literal: true

describe Webhooks::PipelineEventHandler, :integration do
  include_context "with dependabot helper"

  let(:gitlab) { instance_double(Gitlab::Client, accept_merge_request: nil) }

  let(:project) do
    create(
      :project_with_mr,
      auto_merge: auto_merge.present?,
      state: "opened",
      update_from: "test-0.1",
      config_yaml: config_yaml
    )
  end

  let(:config_yaml) do
    {
      "version" => 2,
      "updates" => [{
        "package-ecosystem" => "bundler",
        "directory" => "/",
        "schedule" => {
          "interval" => "weekly"
        },
        "auto-merge" => auto_merge
      }]
    }.to_yaml
  end

  let(:merge_request) { project.merge_requests.first }
  let(:mr_iid) { merge_request.iid }
  let(:auto_merge) { true }

  def event_result(
    name: project.name,
    iid: mr_iid,
    source: "merge_request_event",
    status: "success",
    merge: "can_be_merged"
  )
    described_class.call(
      source: source,
      status: status,
      project_name: name,
      mr_iid: iid,
      merge_status: merge,
      pipeline_id: 1
    )
  end

  before do
    allow(Gitlab::ClientWithRetry).to receive(:current) { gitlab }
  end

  context "with actionable conditions" do
    context "with merge train" do
      let(:auto_merge) { { "merge-train" => true } }
      let(:ref) { "some-ref" }

      before do
        allow(gitlab).to receive(:add_merge_request_to_merge_train)
        allow(gitlab).to receive(:pipeline).with(project.name, 1)
                                           .and_return(Gitlab::ObjectifiedHash.new({ "ref" => ref }))
      end

      it "adds merge request to merge train" do
        expect(event_result).to eq({ skipped: false, message: "Merge request !#{mr_iid} added to merge train" })
        expect(gitlab).to have_received(:add_merge_request_to_merge_train).with(
          project.name,
          merge_request.iid,
          squash: false
        )
      end

      context "with event from merge train pipeline" do
        let(:ref) { "refs/merge-requests/1/train" }

        it "skips event from merge train pipeline" do
          expect(event_result).to eq({ message: "Merge request is already in merge train", skipped: true })
          expect(gitlab).not_to have_received(:add_merge_request_to_merge_train)
        end
      end
    end

    context "without merge train" do
      it "accepts merge request" do
        expect(event_result).to eq({ skipped: false, message: "Merge request !#{mr_iid} accepted" })
        expect(gitlab).to have_received(:accept_merge_request).with(project.name, merge_request.iid, squash: false)
      end
    end

    context "without project configuration" do
      before { project.configuration.destroy! }

      it "raises the missing configuration error" do
        expect { event_result }.to raise_error(Webhooks::HookHandler::MissingConfigError)
      end
    end

    context "with an associated job" do
      let(:config_yaml) do
        <<~YAML
          version: 2
          updates:
            - package-ecosystem: bundler
              directory: "/"
              name: fallback
              schedule:
                interval: weekly
              auto-merge:
                merge-train: true
            - package-ecosystem: bundler
              directory: "/"
              name: job-config
              schedule:
                interval: weekly
              auto-merge: true
        YAML
      end

      let(:update_job) { project.update_jobs.last }

      before do
        allow(gitlab).to receive(:pipeline).and_return(Gitlab::ObjectifiedHash.new({ "ref" => "some-ref" }))
        allow(gitlab).to receive(:add_merge_request_to_merge_train)
        update_job.update!(name: "job-config")
        merge_request.update!(job: update_job, config_name: "job-config")
      end

      it "uses the associated job entry" do
        expect(event_result).to eq({ skipped: false, message: "Merge request !#{mr_iid} accepted" })
        expect(gitlab).to have_received(:accept_merge_request).with(project.name, merge_request.iid, squash: false)
      end

      context "when the job entry is missing" do
        before { update_job.update!(name: "missing") }

        it "does not use the orphan fallback" do
          expect { event_result }.to raise_error(Update::Job::MissingConfigEntryError)
        end
      end
    end
  end

  context "with non actionable conditions" do
    it "skips merge if project is not registered" do
      expect(event_result(name: "doesnt_exist")).to eq(
        { message: "Not dependency update merge request", skipped: true }
      )
    end

    it "skips merge if mr is not found" do
      expect(event_result(iid: 333)).to eq({ message: "Not dependency update merge request", skipped: true })
    end

    it "skips merge if pipeline is not successful" do
      expect(event_result(status: "failed")).to eq({ message: "Pipeline failed", skipped: true })
    end

    it "skips merge if pipeline is not merge request event" do
      expect(event_result(source: "branch")).to eq({ message: "Not a merge request pipeline", skipped: true })
    end

    it "skips merge if mr cannot be merged" do
      expect(event_result(merge: "cannot_be_merged")).to eq({
        message: "Merge request cannot be merged", skipped: true
      })
    end
  end

  context "with auto_merge: false" do
    let(:auto_merge) { false }

    it "skips merge" do
      expect(event_result).to eq({ message: "Auto merge is not enabled", skipped: true })
    end
  end
end
