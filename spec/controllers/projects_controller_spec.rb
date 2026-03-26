# frozen_string_literal: true

describe ProjectsController, :anonymous_access, :integration, type: :request do
  include_context "with api helper"

  let(:project) { create(:project_with_mr) }
  let(:updated_project) { build(:project_with_mr) }

  context "with #all route" do
    it "sorts by name descending", :aggregate_failures do
      api_get("/projects/all.json", { active: "false", sort_by: "name", sort_direction: "desc" })

      expect_status(200)
      names = response.parsed_body["projects"].pluck("name")
      expect(names).to eq(names.sort.reverse)
    end

    it "accepts created_at sort", :aggregate_failures do
      api_get("/projects/all.json", { active: "false", sort_by: "created_at", sort_direction: "asc" })

      expect_status(200)
    end

    it "ignores invalid sort_by values" do
      api_get("/projects/all.json", { active: "false", sort_by: "drop_table" })

      expect_status(200)
    end
  end

  context "with #show route" do
    it "returns project detail as JSON", :aggregate_failures do
      api_get("/projects/#{project.id}")

      expect_status(200)
    end
  end

  context "with #update route" do
    before do
      allow(Dependabot::Projects::Creator).to receive(:call).and_return(updated_project)
      allow(Cron::JobSync).to receive(:call)
    end

    it "triggers project sync" do
      api_put("/projects/#{project.id}")

      expect_status(200)
      expect_json(message: "Project synced successfully!", type: "success")
      expect(Dependabot::Projects::Creator).to have_received(:call).with(
        project.name, access_token: project.gitlab_access_token
      )
      expect(Cron::JobSync).to have_received(:call).with(updated_project)
    end

    context "with non-admin user", :with_auth do
      let(:viewer) { create(:user, role: "viewer") }

      before { sign_in_as(viewer) }

      it "returns forbidden" do
        api_put("/projects/#{project.id}")

        expect_status(403)
      end
    end
  end

  context "with #create route" do
    context "with non-admin user", :with_auth do
      let(:viewer) { create(:user, role: "viewer") }

      before { sign_in_as(viewer) }

      it "returns forbidden" do
        api_post("/projects", { project_name: "test/project" })

        expect_status(403)
      end
    end
  end

  context "with #destroy route" do
    context "with non-admin user", :with_auth do
      let(:viewer) { create(:user, role: "viewer") }

      before { sign_in_as(viewer) }

      it "returns forbidden" do
        api_delete("/projects/#{project.id}")

        expect_status(403)
      end
    end
  end
end
