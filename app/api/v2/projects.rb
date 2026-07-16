# frozen_string_literal: true

module V2
  class Projects < Grape::API
    include Concerns::Auth
    include Concerns::Pagination
    include Concerns::ProjectAccessors

    helpers do
      include ApplicationHelper

      def create_or_sync_project(project_name: project.name, access_token: nil)
        updated_project = Dependabot::Projects::Creator.call(project_name, access_token: access_token)
        Cron::JobSync.call(updated_project)

        updated_project
      end
    end

    namespace :projects do
      desc "Get all projects" do
        detail "Returns all projects registered for dependency updates."
        success model: Entities::Project, examples: [Entities::Project.example_response],
                message: "Successful response"
        is_array true
      end
      params do
        use :pagination_params
      end
      get do
        present paginate(Project.all), with: Entities::Project
      end

      desc "Add project" do
        detail "Registers a project for dependency updates."
        success model: Entities::Project, examples: Entities::Project.example_response,
                message: "Successful response"
        failure [{ code: 409, message: "Project already exists" }]
      end
      params do
        requires :name, type: String, desc: "Project full path"
        optional :gitlab_access_token, type: String, desc: "Project-specific access token"
      end
      post do
        error!("Project already exists", 409) if project(id: project_name)
      rescue ActiveRecord::RecordNotFound
        log(:info, "Registering project '#{project_name}'")
        present create_or_sync_project(project_name: project_name, access_token: params[:gitlab_access_token]), with: Entities::Project
      end

      route_param :id, type: String, desc: "Project ID or URL-encoded full path" do
        desc "Get single project" do
          detail "Returns one project."
          success model: Entities::Project, examples: Entities::Project.example_response,
                  message: "Successful response"
          failure [{ code: 404, message: "Project not found" }]
        end
        get do
          present project, with: Entities::Project
        end

        desc "Update project" do
          detail "Updates project attributes."
          success model: Entities::Project, examples: Entities::Project.example_response,
                  message: "Successful response"
          failure [{ code: 404, message: "Project not found" }]
        end
        params do
          optional :name, type: String, desc: "Project name"
          optional :webhook_id, type: Integer, desc: "Webhook ID"
          optional :web_url, type: String, desc: "Web URL"
          optional :configuration, type: Hash, desc: "Project dependency configuration" do
            optional :updates, type: [JSON], desc: "Updates configuration"
            optional :registries, type: JSON, desc: "Private registries configuration"
          end
        end
        put do
          project.update!(**params.slice(
            :name,
            :webhook_id,
            :web_url
          ))
          project.configuration.update!(**params[:configuration]) if params[:configuration]

          present project, with: Entities::Project
        end

        desc "Remove project" do
          detail "Removes a project from the database."
          success message: "Removed project"
          failure [{ code: 404, message: "Project not found" }]
        end
        delete do
          Dependabot::Projects::Remover.call(project)
        end

        desc "Sync project" do
          detail "Synchronizes project configuration with GitLab."
          success model: Entities::Project, examples: Entities::Project.example_response,
                  message: "Successful response"
          failure [{ code: 404, message: "Project not found" }]
        end
        post :sync do
          present create_or_sync_project(project_name: project.name), with: Entities::Project
        end
      end
    end
  end
end
