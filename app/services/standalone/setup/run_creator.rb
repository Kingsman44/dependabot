# frozen_string_literal: true

module Standalone
  module Setup
    class RunCreator < ApplicationService
      include VulnerabilityEcosystemConcern

      def initialize(project_name:, security_updates_only:)
        @id = ENV.fetch("DEPENDABOT_JOB_ID")
        @project_name = project_name
        @security_updates_only = security_updates_only
      end

      def call
        if security_updates_only && (unsupported_ecosystem? || security_updates_disabled?)
          msg = if unsupported_ecosystem?
                  "Ecosystem not supported for security updates, skipping!"
                else
                  "Security updates are disabled, skipping!"
                end

          raise Dependabot::Job::SkipJobError, msg
        end

        update_job.runs.create!(
          id: id,
          status: Update::Run::RUNNING,
          name: run_name,
          job_token: job_token,
          dependency_names: dependency_names,
          security_updates_only: security_updates_only,
          ignore_rules: false
        )
      end

      private

      attr_reader :id, :project_name, :security_updates_only

      # @return [Project]
      def project
        @project ||= Project.find_by!(name: project_name)
      end

      # @return [Update::Job]
      def update_job
        @update_job ||= project.update_jobs.first
      end

      # @return [String]
      def job_token
        @job_token ||= ENV.fetch("DEPENDABOT_JOB_TOKEN") do
          EncryptHelper.decrypt_deterministic(ENV.fetch("ENCRYPTED_DEPENDABOT_JOB_TOKEN"))
        end
      end

      # @return [Array<String>]
      def dependency_names
        dep_names = StandaloneConfig.dependency_names&.split(",")
        return dep_names if dep_names.present?

        security_updates_only ? Update::TargetDependencies.call(update_job) : []
      end

      # @return [String]
      def run_name
        return Update::Run::SECURITY_UPDATE if security_updates_only

        Update::Run::VERSION_UPDATE
      end

      # @return [Boolean]
      def unsupported_ecosystem?
        advisory_ecosystem(update_job.package_ecosystem).nil?
      end

      # @return [Boolean]
      def security_updates_disabled?
        !update_job.config_entry[:security_updates]
      end
    end
  end
end
