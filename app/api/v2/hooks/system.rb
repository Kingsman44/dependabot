# frozen_string_literal: true

module V2
  module Hooks
    class System < Grape::API
      include Concerns::Hooks

      helpers do
        # Check if event is supported
        #
        # @return [Boolean]
        def event_supported?
          %w[project_create project_destroy project_rename project_transfer].include?(params[:event_name])
        end

        # Check if namespace is allowed for project registration
        #
        # @return [Boolean]
        def allowed_namespace?
          return true unless AppConfig.project_registration_allow_pattern

          params[:path_with_namespace].match?(Regexp.new(AppConfig.project_registration_allow_pattern))
        end
      end

      params do
        requires :event_name, type: String, desc: "Event name"
        optional :path_with_namespace, type: String, desc: "Project full path"
        optional :old_path_with_namespace, type: String, desc: "Project full path before renaming"
      end

      namespace "/hooks/system" do
        desc "Process system hook" do
          detail "Creates or updates a project based on the received system webhook event."
          success [
            { model: Entities::Project, examples: Entities::Project.example_response, message: "Successful response" },
            { code: 204, message: "Skipped because the event is unsupported or the namespace is not allowed" }
          ]
        end
        post :project_registration do
          unless event_supported? && allowed_namespace?
            msg = event_supported? ? "does not match allowed namespace pattern" : "event not supported"

            status 202
            return present({ message: "Skipped, #{msg}" })
          end

          present({
            message: Webhooks::SystemHookHandler.call(
              event_name: params[:event_name],
              project_name: params[:path_with_namespace],
              old_project_name: params[:old_path_with_namespace]
            )
          })
        end
      end
    end
  end
end
