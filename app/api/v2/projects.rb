# frozen_string_literal: true

module V2
  class Projects < Grape::API
    helpers do
      include ApplicationHelper

      def project(id: params[:id])
        args = id.match?(/\d+/) ? { id: id } : { name: id }
        Project.find_by(**args)
      end

      def create_or_sync_project(project_name: project.name, access_token: nil)
        updated_project = Dependabot::Projects::Creator.call(project_name, access_token: access_token)
        Cron::JobSync.call(updated_project)

        updated_project.to_hash
      end
    end

    namespace :projects do
      desc "List all registered projects"
      get do
        Project.all.map(&:to_hash)
      end

      desc "Add new project"
      params do
        requires :project_name, type: String, desc: "Project full path"
        optional :gitlab_access_token, type: String, desc: "Project specific access token"
      end
      post do
        project_name = params[:project_name]
        project = project(id: project_name)
        error!({ error: "Project already exists" }, 409) if project
      rescue Mongoid::Errors::DocumentNotFound
        log(:info, "Registering project '#{project_name}'")
        create_or_sync_project(project_name: project_name, access_token: params[:gitlab_access_token])
      end

      route_param :id, type: String, desc: "Project id or full path" do
        desc "Return single project"
        get do
          project.to_hash
        end

        desc "Update project attributes"
        params do
          optional :name, type: String, desc: "Project name"
          optional :forked_from_id, type: Integer, desc: "Forked from project id"
          optional :forked_from_name, type: String, desc: "Forked from project name"
          optional :webhook_id, type: Integer, desc: "Webhook id"
          optional :web_url, type: String, desc: "Web url"
          optional :configuration, type: Hash do
            optional :updates, type: Array, desc: "Updates configuration"
            optional :registries, type: Hash, desc: "Private registries configuration"
          end
        end
        put do
          project.update_attributes!(**params.slice(
            :name,
            :forked_from_id,
            :forked_from_name,
            :webhook_id,
            :web_url
          ))
          project.configuration.update_attributes!(**params[:configuration]) if params[:configuration]

          project.to_hash
        end

        desc "Remove project"
        delete do
          Dependabot::Projects::Remover.call(project)
        end

        desc "Sync project configuration with GitLab"
        post :sync do
          create_or_sync_project(project_name: project.name)
        end
      end
    end
  end
end
