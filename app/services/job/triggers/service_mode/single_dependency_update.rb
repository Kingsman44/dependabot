# frozen_string_literal: true

module Job
  module Triggers
    module ServiceMode
      module SingleDependencyUpdate
        # Configurations for ecosystem
        #
        # @return [Array]
        def configurations
          (project_name ? [Project.find_by!(name: project_name)] : Project.all).map do |project|
            args = { package_ecosystem: package_ecosystem }
            args[:directory] = directory if directory.present?
            configs = project.configuration&.entries(**args)
            next if configs.blank?

            configs.map { |conf| { project_name: project.name, directory: conf[:directory] } }
          end.flatten.compact
        end
      end
    end
  end
end
