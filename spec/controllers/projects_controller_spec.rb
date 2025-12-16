# frozen_string_literal: true

describe ProjectsController, :anonymous_access, :integration, type: :request do
  include_context "with api helper"

  let(:project) { create(:project_with_mr) }
  let(:updated_project) { build(:project_with_mr) }

  context "with #index route" do
    it "returns projects page", :aggregate_failures do
      api_get("/projects")

      expect_status(200)
    end
  end

  context "with #all route" do
    let!(:active_project) { create(:project, name: "my-active-project") }
    let!(:inactive_project) { create(:project, name: "my-inactive-project", configuration: nil) }
    let!(:another_active) { create(:project, name: "another-active") }

    it "returns all projects when no filters applied" do
      get("/projects/all")

      expect_status(200)
    end

    it "returns only active projects when active=true" do
      get("/projects/all?active=true")

      expect_status(200)
      expect(response.body).to include(active_project.name)
      expect(response.body).to include(another_active.name)
      expect(response.body).not_to include(inactive_project.name)
    end

    it "returns only inactive projects when active=false" do
      get("/projects/all?active=false")

      expect_status(200)
      expect(response.body).to include(inactive_project.name)
      expect(response.body).not_to include(active_project.name)
    end

    it "filters projects by name with case-insensitive search" do
      get("/projects/all?active=true&project_name=ACTIVE")

      expect_status(200)
      expect(response.body).to include(active_project.name)
      expect(response.body).to include(another_active.name)
      expect(response.body).not_to include(inactive_project.name)
    end

    it "combines active filter and name search" do
      get("/projects/all?active=true&project_name=my-active")

      expect_status(200)
      expect(response.body).to include(active_project.name)
      expect(response.body).not_to include(another_active.name)
      expect(response.body).not_to include(inactive_project.name)
    end
  end

  context "with #update route" do
    before do
      allow(Dependabot::Projects::Creator).to receive(:call).and_return(updated_project)
      allow(Cron::JobSync).to receive(:call)
    end

    it "triggers project sync" do
      put("/projects/#{project.id}")

      expect_status(302)
      expect(Dependabot::Projects::Creator).to have_received(:call).with(
        project.name, access_token: project.gitlab_access_token
      )
      expect(Cron::JobSync).to have_received(:call).with(updated_project)
    end
  end
end
