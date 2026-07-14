# frozen_string_literal: true

describe ProjectsController, :anonymous_access, :integration, type: :request do
  include_context "with api helper"

  let(:project) { create(:project_with_mr) }
  let(:updated_project) { build(:project_with_mr) }

  context "with #all route" do
    it "sorts by name descending", :aggregate_failures do
      get("/projects/all", params: { active: "false", sort_by: "name", sort_direction: "desc" }, as: :json)

      expect_status(200)
      names = response.parsed_body["projects"].pluck("name")
      expect(names).to eq(names.sort.reverse)
    end

    it "accepts created_at sort", :aggregate_failures do
      get("/projects/all.json", params: { active: "false", sort_by: "created_at", sort_direction: "asc" }, as: :json)

      expect_status(200)
    end

    it "ignores invalid sort_by values" do
      get("/projects/all", params: { active: "false", sort_by: "drop_table" }, as: :json)

      expect_status(200)
    end
  end

  context "with #show route" do
    let(:project) do
      create(
        :project_with_mr,
        config_yaml: <<~YAML
          version: 2
          updates:
            - package-ecosystem: bundler
              directories:
                - /api
                - /web
              schedule:
                interval: weekly
        YAML
      )
    end

    it "returns plural job scope as JSON", :aggregate_failures do
      get("/projects/#{project.id}", as: :json)

      expect_status(200)
      body = JSON.parse(response.body, symbolize_names: true)
      expect(body.fetch(:jobs).sole).to include(directories: ["/api", "/web"])
      expect(body.fetch(:jobs).sole).not_to have_key(:directory)
    end
  end

  context "with #update route" do
    before do
      allow(State::ProjectConfigurationSyncJob).to receive(:perform_later)
      allow(State::MergeRequestSyncJob).to receive(:perform_later)
    end

    it "triggers project sync" do
      put("/projects/#{project.id}", as: :json)

      expect_status(200)
      expect_json(message: "Triggered project configuration and merge request synchronization!", type: "success")
      expect(State::ProjectConfigurationSyncJob).to have_received(:perform_later).with(project.id)
      expect(State::MergeRequestSyncJob).to have_received(:perform_later).with(project.id)
    end

    context "with non-admin user", :with_auth do
      let(:viewer) { create(:user, role: "viewer") }

      before { sign_in_as(viewer) }

      it "returns forbidden" do
        put("/projects/#{project.id}", as: :json)

        expect_status(403)
      end
    end
  end

  context "with #create route" do
    context "with non-admin user", :with_auth do
      let(:viewer) { create(:user, role: "viewer") }

      before { sign_in_as(viewer) }

      it "returns forbidden" do
        post("/projects", params: { project_name: "test/project" }, as: :json)

        expect_status(403)
      end
    end
  end

  context "with #destroy route" do
    context "with non-admin user", :with_auth do
      let(:viewer) { create(:user, role: "viewer") }

      before { sign_in_as(viewer) }

      it "returns forbidden" do
        delete("/projects/#{project.id}", as: :json)

        expect_status(403)
      end
    end
  end

  context "with #toggle route" do
    context "with enabled param set to true" do
      before do
        project.update!(enabled: false)
        put("/projects/#{project.id}/toggle", params: { enabled: true })
      end

      it "enables project", :aggregate_failures do
        expect_status(200)
        expect(project.reload.enabled).to be(true)
      end
    end

    context "with enabled param set to false" do
      before do
        project.update!(enabled: true)
        put("/projects/#{project.id}/toggle", params: { enabled: false })
      end

      it "disables project", :aggregate_failures do
        expect_status(200)
        expect(project.reload.enabled).to be(false)
      end
    end

    context "with non-admin user", :with_auth do
      let(:viewer) { create(:user, role: "viewer") }

      before { sign_in_as(viewer) }

      it "returns forbidden" do
        put("/projects/#{project.id}/toggle", params: { enabled: true })

        expect_status(403)
      end
    end
  end
end
