# frozen_string_literal: true

module Dependabot
  module Update
    module ServiceMode
      module Runner
        include ServiceHelpersConcern

        using Rainbow

        # Initialize gitlab client and sync config and run update
        #
        # @return [void]
        def call
          init_gitlab(project)
          sync_config
          persist_dependency_files

          super
        end

        private

        delegate :configuration, to: :project, prefix: :project

        # Fetch up to date config if app is not integrated
        #
        # @return [void]
        def sync_config
          return if AppConfig.integrated?

          new_config = fetch_config
          configuration = Configuration.find_by!(project_id: project.id)
          configuration.update!(
            forked: new_config.forked,
            updates: new_config.updates,
            registries: new_config.registries
          )
        end

        # Persisted project
        #
        # @return [Project]
        def project
          @project ||= Project.find_by!(name: project_name)
        end

        # Save list of processed dependency files
        #
        # @return [void]
        def persist_dependency_files
          dep_files = fetcher.files.flatten.map { |file| File.join(file.directory, file.name).delete_prefix("/") }

          project.update_jobs
                 .find_by(package_ecosystem: package_ecosystem, directory: directory)
                 .update!(dependency_files: dep_files)
        end

        # No-op method to skip vulnerability fetching in service mode
        #
        # @return [void]
        def fetch_vulnerabilities; end
      end
    end
  end
end
