# frozen_string_literal: true

module Job
  module Triggers
    module ServiceMode
      # :reek:ModuleInitialize
      module DependencyUpdate
        include UpdateRunHelper

        # Override initialize to accept run_id only in non-standalone mode
        #
        # @param [Integer] run_id
        def initialize(run_id)
          @run_id = run_id
        end

        # Run dependency updates for single configuration entry
        # In service mode, all configuration entries are split per job
        #
        # @return [void]
        def call
          run_update(config_entry, run_id)

          validate_errors!
        ensure
          save_execution_details
        end

        private

        attr_reader :run_id

        # Dependency update run
        #
        # @return [Update::Run]
        def update_run
          @update_run ||= Update::Run.includes(job: :project).find(run_id)
        end

        # Get config entry for current update run
        #
        # @return [Hash]
        def config_entry
          @config_entry ||= project.configuration.entry(
            **{ name: update_run.job.name, package_ecosystem: package_ecosystem, directory: directory }.compact
          )
        end

        # Project name
        #
        # @return [String]
        def project_name
          project.name
        end

        # Package ecosystem
        #
        # @return [String]
        def package_ecosystem
          update_run.job.package_ecosystem
        end

        # Directory
        #
        # @return [String]
        def directory
          update_run.job.directory
        end

        # Project
        #
        # @return [Project]
        def project
          update_run.job.project
        end

        # Persist execution details
        #
        # @return [void]
        def save_execution_details
          log(:debug, "Saving execution details for dependency update run")
          finished_at = Time.zone.now
          failures = UpdateFailures.update_failures
          impossible_updates = UpdateFailures.update_impossible_failures
          status = if !failures.empty?
                     Update::Run::FAILED
                   elsif !impossible_updates.empty?
                     Update::Run::WARNING
                   else
                     Update::Run::SUCCESS
                   end

          update_run_details(
            update_run: update_run,
            finished_at: finished_at,
            status: status,
            errors: failures
          )
          update_project_details(
            project: project,
            finished_at: finished_at,
            status: status
          )
        end
      end
    end
  end
end
