# frozen_string_literal: true

module Job
  module Triggers
    module ServiceMode
      module SingleDependencyUpdate
        # Configurations for ecosystem
        #
        # @return [Array]
        def configurations
          return @configurations if @configurations

          args = { package_ecosystem: package_ecosystem, directory: directory }.compact
          projects = project_name ? [Project.find_by!(name: project_name)] : Project.all

          log(:info, "Finding configurations for #{args} in #{projects.size} project(s)")
          @configurations = projects.filter_map do |project|
            log(:debug, "Checking project '#{project.name}' for matching configurations")
            configs = project.configuration&.entries(**args)
            next if configs.blank?

            configs.map { |conf| { project_name: project.name, config_entry: conf } }
          end.flatten
        end
      end
    end
  end
end
