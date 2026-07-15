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

    it "has many vulnerability issues" do
      issue = create(:vulnerability_issue, update_job: update_job, project: project)

      expect(update_job.vulnerability_issues).to include(issue)
    end

    it "destroys vulnerability issues on destroy" do
      issue = create(:vulnerability_issue, update_job: update_job, project: project)

      update_job.destroy!

      expect(VulnerabilityIssue.exists?(issue.id)).to be(false)
    end
  end

  describe "#config_entry" do
    let(:config_yaml) do
      <<~YAML
        version: 2
        updates:
          - package-ecosystem: bundler
            directory: "/api"
            name: other
            schedule:
              interval: daily
          - package-ecosystem: bundler
            directory: "/api"
            name: api
            schedule:
              interval: weekly
      YAML
    end
    let(:project) { create(:project, config_yaml: config_yaml) }
    let(:update_job) do
      create(:update_job, project: project, name: "api", package_ecosystem: "bundler", directories: ["/api"])
    end

    it "returns the entry matching all job identity fields" do
      expect(update_job.config_entry).to include(
        name: "api",
        package_ecosystem: "bundler",
        directory: "/api"
      )
    end

    context "with multidirectory configuration" do
      let(:config_yaml) do
        <<~YAML
          version: 2
          updates:
            - package-ecosystem: bundler
              name: monorepo
              directories:
                - /api
                - /web
              schedule:
                interval: weekly
        YAML
      end
      let(:update_job) do
        create(:update_job, project: project, name: "monorepo", package_ecosystem: "bundler",
                            directories: ["/web", "/api"])
      end

      it "matches the complete configured scope" do
        expect(update_job.config_entry).to include(
          name: "monorepo", package_ecosystem: "bundler", directories: ["/api", "/web"]
        )
      end
    end

    context "when the entry is missing" do
      let(:update_job) do
        create(:update_job, project: project, name: "missing", package_ecosystem: "bundler", directories: ["/api"])
      end

      it "raises a specific error with the job identity" do
        expect { update_job.config_entry }.to raise_error(described_class::MissingConfigEntryError) do |error|
          expect(error.message).to include("missing", "bundler", "/api")
        end
      end
    end

    context "when the project configuration is missing" do
      before do
        project.configuration.destroy!
        project.reload
      end

      it "raises the same specific error" do
        expect { update_job.config_entry }.to raise_error(described_class::MissingConfigEntryError)
      end
    end
  end
end
