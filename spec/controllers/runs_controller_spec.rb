# frozen_string_literal: true

describe RunsController, :anonymous_access, :integration, type: :request do
  include_context "with api helper"

  let(:project) { create(:project) }
  let(:update_job) { project.update_jobs.first }
  let(:update_run) { create(:update_run_with_failures, job: update_job) }

  it "returns update run as JSON", :aggregate_failures do
    get("/projects/runs/#{update_run.id}", as: :json)

    expect_status(200)
    expect_json({
      id: update_run.id,
      name: update_run.name,
      project_id: project.id,
      project_name: project.name
    })
  end
end
