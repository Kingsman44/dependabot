# frozen_string_literal: true

describe MergeRequest, :integration do
  let(:project) { create(:project) }
  let(:merge_request) { create(:merge_request, project: project) }
  let(:update_job) { create(:update_job, project: project) }
  let(:update_run) { create(:update_run, job: update_job) }

  describe "associations" do
    it "has many update runs through join table" do
      merge_request.update_runs << update_run

      expect(merge_request.update_runs).to include(update_run)
    end

    it "belongs to a job" do
      merge_request.update!(job: update_job)

      expect(merge_request.reload.job).to eq(update_job)
    end

    it "allows nil job" do
      expect(merge_request.job).to be_nil
    end

    it "nullifies job reference when job is destroyed" do
      merge_request.update!(job: update_job)

      update_job.destroy!

      expect(merge_request.reload.update_job_id).to be_nil
    end
  end
end
