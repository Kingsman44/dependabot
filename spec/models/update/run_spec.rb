# frozen_string_literal: true

describe Update::Run, :integration do
  let(:update_run) { create(:update_run) }
  let(:merge_request) { create(:merge_request, project: update_run.job.project) }

  describe "associations" do
    let(:warning) { create(:update_warning, run: update_run) }

    it "has many merge requests through join table" do
      update_run.merge_requests << merge_request

      expect(update_run.merge_requests).to include(merge_request)
    end

    it "does not duplicate merge request associations" do
      update_run.merge_requests << merge_request

      expect { update_run.merge_requests << merge_request }.to raise_error(ActiveRecord::RecordNotUnique)
      expect(update_run.merge_requests.count).to eq(1)
    end

    it "owns warning rows" do
      expect(update_run.warnings).to contain_exactly(warning)
    end
  end

  describe "upstream callback persistence" do
    subject(:run) { create(:update_run, :running, job_token: "secret-token") }

    it "supports upstream callback persistence fields", :aggregate_failures do
      expect(run).to be_running
      expect(run.job_token).to eq("secret-token")
      expect(run.dependency_names).to eq([])
      expect(run.dependency_group_to_refresh).to be_nil
      expect(run.ignore_rules).to be(false)
      expect(run.security_updates_only).to be(false)
      expect(run.ecosystem_versions).to eq({})
      expect(run.ecosystem_meta).to eq({})
      expect(run.cooldown_meta).to eq({})
    end

    it "supports system failure status" do
      run.system_failure!

      expect(run).to be_system_failure
    end
  end
end
