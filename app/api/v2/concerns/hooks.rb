# frozen_string_literal: true

module V2
  module Concerns
    module Hooks
      extend ActiveSupport::Concern

      included do
        helpers do
          # Full project path
          #
          # @return [String]
          def project_name
            params.dig(:project, :path_with_namespace)
          end

          # Project
          #
          # @return [Project]
          def project
            Project.find_by!(name: project_name)
          end
        end

        before do
          gitlab_auth_token = CredentialsConfig.gitlab_auth_token
          # Skip authentication if no token is set
          next unless gitlab_auth_token

          gitlab_token = headers["x-gitlab-token"] || ""
          next if ActiveSupport::SecurityUtils.secure_compare(gitlab_token, gitlab_auth_token)

          error!("Invalid gitlab authentication token", 401)
        end
      end
    end
  end
end
