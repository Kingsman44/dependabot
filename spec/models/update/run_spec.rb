# frozen_string_literal: true

describe Update::Run, :integration do
  let(:update_run) { create(:update_run) }
  let(:merge_request) { create(:merge_request, project: update_run.job.project) }

  describe "associations" do
    it "has many merge requests through join table" do
      update_run.merge_requests << merge_request

      expect(update_run.merge_requests).to include(merge_request)
    end

    it "does not duplicate merge request associations" do
      update_run.merge_requests << merge_request

      expect { update_run.merge_requests << merge_request }.to raise_error(ActiveRecord::RecordNotUnique)
      expect(update_run.merge_requests.count).to eq(1)
    end
  end
end
