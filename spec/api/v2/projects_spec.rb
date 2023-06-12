# frozen_string_literal: true

api_prefix = "/api/v2/projects"

describe V2::Projects, :aggregate_failures, type: :request do
  include_context "with api helper"

  describe api_prefix do
    let(:path) { api_prefix }
    let(:project) { build(:project) }

    context "get" do
      before do
        allow(Project).to receive(:all).and_return([project])
      end

      it "lists registered projects" do
        get(path)

        expect_status(200)
        expect(response.body).to eq([project.to_hash].to_json)
      end
    end

    context "create", :integration do
      let(:project_access_token) { "test-token" }
      let(:creator_return) { project }

      before do
        allow(Dependabot::Projects::Creator).to receive(:call) { creator_return }
        allow(Cron::JobSync).to receive(:call).with(project)
      end

      context "with new project" do
        it "creates project and jobs" do
          post_json(path, { project_name: project.name, gitlab_access_token: project_access_token })

          expect_status(201)
          expect_json(project.to_hash.deep_symbolize_keys)
          expect(Cron::JobSync).to have_received(:call).with(project)
          expect(Dependabot::Projects::Creator).to have_received(:call).with(
            project.name,
            access_token: project_access_token
          )
        end
      end

      context "with existing project" do
        let(:project) { create(:project) }

        it "returns error" do
          post_json(path, { project_name: project.name })
          expect_status(409)
          expect_json(error: "Project already exists")
        end
      end
    end
  end

  describe "#{api_prefix}/:id", :integration do
    let(:path) { api_prefix }
    let(:project) { create(:project) }

    context "get" do
      it "returns single project using project name" do
        get("#{path}/#{CGI.escape(project.name)}")

        expect_status(200)
        expect_json(project.to_hash.deep_symbolize_keys)
      end

      it "returns single project using project id" do
        get("#{path}/#{project.id}")

        expect_status(200)
        expect_json(project.to_hash.deep_symbolize_keys)
      end

      it "returns 404 when project is not found" do
        get("#{path}/not-found")

        expect_status(404)
        expect_json(error: 'Document not found for class Project with attributes {:name=>"not-found"}.')
      end
    end

    context "update" do
      let(:registries) do
        {
          "ghcr" => {
            "type" => "docker_registry",
            "registry" => "ghcr.io",
            "username" => "octocat",
            "password" => "secret"
          }
        }
      end

      it "updates project" do
        put_json("#{path}/#{project.id}", { name: "updated-name", configuration: { registries: registries } })

        project.reload

        expect_status(200)
        expect_json(project.to_hash.deep_symbolize_keys)
        expect(project.name).to eq("updated-name")
        expect(project.configuration.registries).to eq(Registries.new(registries))
      end
    end

    context "delete" do
      it "removes registered project and jobs" do
        delete("#{path}/#{project.id}")

        expect_status(204)
        expect(Project.where(id: project.id).first).to be_nil
      end
    end

    context "sync" do
      before do
        allow(Dependabot::Projects::Creator).to receive(:call) { project }
        allow(Cron::JobSync).to receive(:call).with(project)
      end

      it "syncs project" do
        post("#{path}/#{project.id}/sync")

        expect(Dependabot::Projects::Creator).to have_received(:call).with(project.name, access_token: nil)
        expect(Cron::JobSync).to have_received(:call).with(project)
        expect_json(project.to_hash.deep_symbolize_keys)
      end
    end
  end
end
