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
  end
end
