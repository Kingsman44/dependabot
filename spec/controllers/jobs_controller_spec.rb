# frozen_string_literal: true

describe JobsController, :anonymous_access, :integration, type: :request do
  include_context "with api helper"

  let(:project) { create(:project) }
  let(:update_job) { project.update_jobs.first }

  context "with execute action" do
    before do
      allow(Update::Schedulers::UpdateCycleScheduler).to receive(:call)
    end

    it "enqueues dependency update job", :aggregate_failures do
      put("/projects/jobs/#{update_job.id}/execute")

      expect_status(200)
      expect(Update::Schedulers::UpdateCycleScheduler).to have_received(:call).with(update_job: update_job)
    end

    context "with non-admin user", :with_auth do
      let(:viewer) { create(:user, role: "viewer") }

      before { sign_in_as(viewer) }

      it "returns forbidden" do
        put("/projects/jobs/#{update_job.id}/execute")

        expect_status(403)
      end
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

    context "with non-admin user", :with_auth do
      let(:viewer) { create(:user, role: "viewer") }

      before { sign_in_as(viewer) }

      it "returns forbidden" do
        put("/projects/jobs/#{update_job.id}/toggle", params: { enabled: true })

        expect_status(403)
      end
    end
  end

  context "with show action" do
    it "returns flat job attributes with project_name and project_id", :aggregate_failures do
      get("/projects/jobs/#{update_job.id}/show", as: :json)

      expect_status(200)
      body = JSON.parse(response.body, symbolize_names: true)

      expect(body).to include(
        id: update_job.id,
        package_ecosystem: update_job.package_ecosystem,
        directories: update_job.directories,
        cron: update_job.cron,
        enabled: update_job.enabled,
        project_name: project.name,
        project_id: project.id,
        project_enabled: project.enabled
      )
      expect(body.keys).to include(:dependency_files, :next_run_at, :last_run_status, :last_executed, :open_mrs)
      expect(body).not_to have_key(:directory)
    end

    context "when project is disabled" do
      before { project.update!(enabled: false) }

      it "returns project_enabled as false" do
        get("/projects/jobs/#{update_job.id}/show", as: :json)

        body = JSON.parse(response.body, symbolize_names: true)
        expect(body[:project_enabled]).to be(false)
      end
    end
  end

  context "with runs action" do
    let!(:run) { create(:update_run, job: update_job) }

    it "returns only runs and pagination without job or project data", :aggregate_failures do
      get("/projects/jobs/#{update_job.id}/runs", as: :json)

      expect_status(200)
      body = JSON.parse(response.body, symbolize_names: true)

      expect(body).to have_key(:runs)
      expect(body).to have_key(:pagination)
      expect(body).not_to have_key(:job)
      expect(body).not_to have_key(:project)
      expect(body[:runs].first).to include(id: run.id, status: "success")
      expect(body[:pagination]).to include(:has_next_page, :end_cursor)
    end
  end
end
