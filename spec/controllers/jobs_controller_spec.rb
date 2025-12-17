# frozen_string_literal: true

describe JobsController, :anonymous_access, :integration, type: :request do
  include_context "with api helper"

  let(:project) { create(:project) }
  let(:update_job) { project.update_jobs.first }
  let(:job_name) { update_job.name }

  context "with execute action" do
    before do
      allow(UpdateRunnerJob).to receive(:perform_later)
    end

    it "enqueues dependency update job", :aggregate_failures do
      put("/projects/jobs/#{update_job.id}/execute")

      expect_status(200)
      expect(UpdateRunnerJob).to have_received(:perform_later).with(
        project_name: project.name,
        package_ecosystem: update_job.package_ecosystem,
        directory: update_job.directory
      )
    end
  end

  context "with toggle action" do
    context "with enabled param set to true" do
      before do
        update_job.update!(enabled: false)
        put("/projects/jobs/#{update_job.id}/toggle", params: { enabled: true })
      end

      it "enables update job", :aggregate_failures do
        expect_status(200)
        expect(update_job.reload.enabled).to be(true)
      end
    end

    context "with enabled param set to false" do
      before do
        update_job.update!(enabled: true)
        put("/projects/jobs/#{update_job.id}/toggle", params: { enabled: false })
      end

      it "disables update job", :aggregate_failures do
        expect_status(200)
        expect(update_job.reload.enabled).to be(false)
      end
    end
  end
end
