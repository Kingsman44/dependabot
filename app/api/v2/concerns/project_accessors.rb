# frozen_string_literal: true

module V2
  module Concerns
    module ProjectAccessors
      extend ActiveSupport::Concern

      included do
        helpers do
          # Project name parameter
          #
          # @return [String]
          def project_name
            params[:name]
          end

          # Find project by id or name
          #
          # @param [<String, Integer>] id
          # @return [Project]
          def project(id: nil)
            id ||= params[:id]
            find_args = id.match?(/\d+/) ? { id: id.to_i } : { name: id }

            Project.find_by!(**find_args)
          end
        end
      end
    end
  end
end
