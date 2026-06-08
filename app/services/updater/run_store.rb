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
    end

    attr_reader :run

    # @param run [Update::Run, nil]
    def initialize(run = nil)
      @run = run
    end

    # @return [Update::Run]
    def create_run!(
      update_job:,
      dependency_names: [],
      dependency_group_to_refresh: nil,
      ignore_rules: false,
      security_updates_only: false,
      started_at: Time.zone.now
    )
      @run = Update::Run.new(
        job: update_job,
        status: Update::Run::RUNNING,
        created_at: started_at,
        dependency_names: dependency_names,
        dependency_group_to_refresh: dependency_group_to_refresh,
        ignore_rules: ignore_rules,
        security_updates_only: security_updates_only
      ).tap(&:generate_job_token)
    end

    # @param job_id [String, Integer]
    # @return [Update::Run, nil]
    def find(job_id)
      return unless run
      return run if run.id.blank?

      run if run.id.to_s == job_id.to_s
    end
  end
end
