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

  describe "#config_entry" do
    let(:config_yaml) do
      <<~YAML
        version: 2
        updates:
          - package-ecosystem: bundler
            directory: "/api"
            name: api
            schedule:
              interval: weekly
      YAML
    end
    let(:project) { create(:project, config_yaml: config_yaml) }
    let(:update_job) do
      create(:update_job, project: project, name: "api", package_ecosystem: "bundler", directory: "/api")
    end

    it "returns the entry matching all job identity fields" do
      expect(update_job.config_entry).to include(
        name: "api",
        package_ecosystem: "bundler",
        directory: "/api"
      )
    end
  end
end
