# frozen_string_literal: true

describe Update::Job, :integration do
  let(:project) { create(:project) }
  let(:update_job) { create(:update_job, project: project) }

  describe "associations" do
    it "has many merge requests" do
      merge_request = create(:merge_request, project: project, job: update_job)

      expect(update_job.merge_requests).to include(merge_request)
    end

    it "nullifies merge request job reference on destroy" do
      merge_request = create(:merge_request, project: project, job: update_job)

      update_job.destroy!

      expect(merge_request.reload.update_job_id).to be_nil
    end
  end
end
