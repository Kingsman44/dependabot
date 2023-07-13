# frozen_string_literal: true

require_relative "../authenticated_endpoint"
require_relative "../paginated_endpoint"

describe V2::UpdateJobs, :integration, type: :request do
  include_context "with api helper"

  describe "/update_jobs", :aggregate_failures do
    let(:path) { "/api/v2/update_jobs" }
    let(:update_job) { create(:update_job, package_ecosystem: Faker::Alphanumeric.alpha(number: 10)) }

    context "basic auth integraton" do
      before do
        api_get(path)
      end

      it_behaves_like "basic auth endpoint"
    end

    context "get" do
      it "returns all update jobs" do
        api_get(path, package_ecosystem: update_job.package_ecosystem)

        expect_status(200)
        expect_entity_response(Update::Job::Entity, [update_job])
      end

      context "with pagination" do
        before do
          create(:update_job, project: update_job.project, package_ecosystem: update_job.package_ecosystem)

          api_get(path, package_ecosystem: update_job.package_ecosystem)
        end

        it_behaves_like "paginated endpoint", { total: 2, total_pages: 1 }
      end
    end
  end

  describe "/update_jobs/:id", :aggregate_failures do
    let(:path) { "/api/v2/update_jobs/#{update_job.id}" }
    let(:update_job) { create(:update_job) }

    context "get" do
      it "returns single update job" do
        api_get(path)

        expect_status(200)
        expect_entity_response(Update::Job::Entity, update_job)
      end
    end

    context "post" do
      let(:project) { update_job.project }

      before do
        allow(UpdateRunnerJob).to receive(:perform_later)
      end

      it "triggers updates" do
        api_post(path)

        expect_status(201)
        expect_json({ message: "Triggered dependency update job" })
        expect(UpdateRunnerJob).to have_received(:perform_later).with(
          project_name: project.name,
          package_ecosystem: update_job.package_ecosystem,
          directory: update_job.directory
        )
      end
    end
  end

  describe "/projects/:id/update_jobs", :aggregate_failures do
    let(:path) { "/api/v2/projects/#{project.id}/update_jobs" }
    let(:project) { create(:project) }
    let(:update_job) { project.update_jobs.first }

    context "get" do
      it "returns all update jobs for project" do
        api_get(path)

        expect_status(200)
        expect_entity_response(Update::Job::Entity, [update_job])
      end
    end
  end
end
