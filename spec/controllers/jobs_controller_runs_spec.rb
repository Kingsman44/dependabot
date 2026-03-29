# frozen_string_literal: true

describe JobsController, "#runs", :anonymous_access, :integration, type: :request do
  include_context "with api helper"

  let(:project) { create(:project) }
  let(:update_job) { project.update_jobs.first }

  context "with recent runs" do
    let!(:merge_request) { create(:merge_request, project: project) }
    let!(:runs) do
      (1..7).map do |i|
        run = create(:update_run, job: update_job, status: i.even? ? "success" : "failed")
        run.update!(created_at: i.days.ago)
        run.merge_requests << merge_request if i <= 2
        run
      end
    end

    it "returns job with first page of 6 runs", :aggregate_failures do
      get("/projects/jobs/#{update_job.id}/runs", as: :json)

      expect_status(200)

      body = JSON.parse(response.body, symbolize_names: true)

      expect(body[:project]).to include(id: project.id, name: project.name)
      expect(body[:job][:id]).to eq(update_job.id)
      expect(body[:runs].length).to eq(6)
    end

    it "returns runs ordered by most recent first" do
      get("/projects/jobs/#{update_job.id}/runs", as: :json)

      body = JSON.parse(response.body, symbolize_names: true)
      run_ids = body[:runs].pluck(:id)

      expect(run_ids).to eq(runs.first(6).map(&:id))
    end

    it "includes merge requests for each run", :aggregate_failures do
      get("/projects/jobs/#{update_job.id}/runs", as: :json)

      body = JSON.parse(response.body, symbolize_names: true)
      first_run = body[:runs].first

      expect(first_run[:merge_requests].length).to eq(1)
      expect(first_run[:merge_requests].first).to include(
        iid: merge_request.iid,
        web_url: merge_request.web_url
      )
    end

    it "includes run status and created_at" do
      get("/projects/jobs/#{update_job.id}/runs", as: :json)

      body = JSON.parse(response.body, symbolize_names: true)
      first_run = body[:runs].first

      expect(first_run).to include(:id, :status, :created_at, :merge_requests)
    end

    it "returns pagination with has_next_page and end_cursor", :aggregate_failures do
      get("/projects/jobs/#{update_job.id}/runs", as: :json)

      body = JSON.parse(response.body, symbolize_names: true)

      expect(body[:pagination][:has_next_page]).to be(true)
      expect(body[:pagination][:end_cursor]).to be_a(String)
    end

    it "returns next page when cursor is provided", :aggregate_failures do
      get("/projects/jobs/#{update_job.id}/runs", as: :json)

      first_page = JSON.parse(response.body, symbolize_names: true)
      cursor = first_page[:pagination][:end_cursor]

      get("/projects/jobs/#{update_job.id}/runs", params: { page: cursor }, as: :json)

      second_page = JSON.parse(response.body, symbolize_names: true)

      expect(second_page[:runs].length).to eq(1)
      expect(second_page[:runs].first[:id]).to eq(runs.last.id)
      expect(second_page[:pagination][:has_next_page]).to be(false)
      expect(second_page[:pagination][:end_cursor]).to be_nil
    end
  end

  context "without runs" do
    it "returns empty runs array with no next page", :aggregate_failures do
      get("/projects/jobs/#{update_job.id}/runs", as: :json)

      body = JSON.parse(response.body, symbolize_names: true)

      expect(body[:runs]).to eq([])
      expect(body[:pagination][:has_next_page]).to be(false)
    end
  end

  context "with non-admin user", :with_auth do
    let(:viewer) { create(:user, role: "viewer") }

    before { sign_in_as(viewer) }

    it "returns forbidden" do
      get("/projects/jobs/#{update_job.id}/runs", as: :json)

      expect_status(403)
    end
  end
end
