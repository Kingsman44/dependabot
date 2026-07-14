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

  describe "validations" do
    let(:group_name) { "production" }

    before { create(:merge_request, project: project, job: update_job, dependency_group_name: group_name) }

    it "prevents duplicate open grouped merge requests for the same update job" do
      duplicate = build(:merge_request, project: project, job: update_job, dependency_group_name: group_name)

      expect(duplicate).not_to be_valid
      expect(duplicate.errors[:dependency_group_name]).to include("has already been taken")
    end

    it "allows closed grouped merge requests for the same update job" do
      closed_mr = build(:merge_request, project: project, job: update_job, state: "closed",
                                        dependency_group_name: group_name)

      expect(closed_mr).to be_valid
    end

    it "allows the same group for a different update job" do
      other_job = create(:update_job, project: project)
      merge_request = build(:merge_request, project: project, job: other_job, dependency_group_name: group_name)

      expect(merge_request).to be_valid
    end
  end

  describe "changed directory persistence" do
    it "stores concrete changed directories" do
      merge_request = create(:merge_request, changed_directories: ["/api", "/web"])

      expect(merge_request.reload.changed_directories).to eq(["/api", "/web"])
    end
  end

  describe "grouped update persistence" do
    let(:dependency_changes) do
      [
        { "name" => "rails", "version" => "8.1.0", "previous-version" => "8.0.0", "directory" => "/" },
        { "name" => "rack", "version" => "3.2.0", "previous-version" => "3.1.0", "directory" => "/" }
      ]
    end

    let!(:merge_request) do
      create(:merge_request, dependency_group_name: "production-minor-patch", dependency_changes: dependency_changes)
    end

    it "persists grouped update identity and dependency changes", :aggregate_failures do
      expect(merge_request.dependency_group_name).to eq("production-minor-patch")
      expect(merge_request.dependency_changes).to eq(dependency_changes)
      expect(merge_request.dependency_names).to eq(%w[rails rack])
    end
  end
end
