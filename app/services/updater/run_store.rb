# frozen_string_literal: true

module Updater
  # Single-run in-memory holder used by standalone mode callback flow
  class RunStore
    class << self
      # @return [Updater::RunStore]
      def instance
        @instance ||= new
      end

      # @return [void]
      def reset!
        @instance = nil
      end

      # @return [Update::Run]
      delegate :initialize_from_environment!, to: :instance
    end

    attr_reader :run

    # @param run [Update::Run, nil]
    def initialize(run = nil)
      @run = run
    end

    # @return [Update::Run]
    def initialize_from_environment!
      create_run!(
        id: ENV.fetch("DEPENDABOT_JOB_ID"),
        job_token: ENV.fetch("DEPENDABOT_JOB_TOKEN"),
        update_job: standalone_context.update_job
      )
    end

    # @return [Update::Run]
    def create_run!(
      update_job:,
      dependency_names: [],
      dependency_group_to_refresh: nil,
      ignore_rules: false,
      security_updates_only: false,
      started_at: Time.zone.now,
      id: nil,
      job_token: nil
    )
      @run = build_run(
        update_job: update_job,
        dependency_names: dependency_names,
        dependency_group_to_refresh: dependency_group_to_refresh,
        ignore_rules: ignore_rules,
        security_updates_only: security_updates_only,
        started_at: started_at,
        id: id
      ).tap { |record| record.job_token = job_token.presence || record.generate_job_token }
    end

    # @param job_id [String, Integer]
    # @return [Update::Run, nil]
    def find(job_id)
      return unless run
      return unless run.id.to_s == job_id.to_s

      run
    end

    private

    # @return [Dependabot::Job::Context::Standalone]
    def standalone_context
      Dependabot::Job::Context::Standalone.new(
        project_name: ENV.fetch("STANDALONE_PROJECT_NAME"),
        package_ecosystem: ENV.fetch("STANDALONE_PACKAGE_ECOSYSTEM"),
        directory: ENV["STANDALONE_DIRECTORY"],
        config_name: ENV["STANDALONE_CONFIG_NAME"]
      )
    end

    # @return [Update::Run]
    def build_run(**attributes)
      Update::Run.new(
        id: attributes[:id],
        job: attributes[:update_job],
        status: Update::Run::RUNNING,
        created_at: attributes[:started_at],
        dependency_names: attributes[:dependency_names],
        dependency_group_to_refresh: attributes[:dependency_group_to_refresh],
        ignore_rules: attributes[:ignore_rules],
        security_updates_only: attributes[:security_updates_only]
      )
    end
  end
end
