# frozen_string_literal: true

module Updater
  # Single-run in-memory run store used by the standalone callback server flow
  #
  # Standalone mode is stateless and runs a single update per process, so only one
  # run is held in memory. Runs are unpersisted {Update::Run} instances (the standalone
  # environment uses the NullDB adapter), avoiding any schema drift from the model.
  # Service mode prepends {Updater::ServiceMode::RunStore} to persist runs through ActiveRecord.
  #
  # :reek:DataClump
  # :reek:TooManyMethods
  class RunStore
    include ServiceModeConcern

    def initialize
      @run = nil
      @sequence = 0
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
        id: next_id,
        job: update_job,
        status: Update::Run::RUNNING,
        created_at: started_at,
        dependency_names: dependency_names,
        dependency_group_to_refresh: dependency_group_to_refresh,
        ignore_rules: ignore_rules,
        security_updates_only: security_updates_only
      )
    end

    # @return [Update::Run, nil]
    def find(job_id)
      run if run && run.id == job_id.to_i
    end

    # @return [String]
    def set_token!(run, token)
      run.job_token = token
    end

    # @return [Boolean]
    def verify_token(run, candidate_token)
      return false if run.job_token.blank? || candidate_token.blank?

      ActiveSupport::SecurityUtils.secure_compare(run.job_token, candidate_token)
    end

    # @return [void]
    def fail_run!(run, error:)
      record_failure(run, error_type: "container_crash", error_details: failure_details(error))
      finalize_run!(run, base_commit_sha: run.base_commit_sha, status: Update::Run::SYSTEM_FAILURE)
    end

    # @return [void]
    def finalize_run!(run, base_commit_sha:, status:)
      run.assign_attributes(
        base_commit_sha: base_commit_sha, status: status, finished_at: Time.zone.now, job_token: nil
      )
    end

    # @return [Update::Failure]
    def record_failure(run, error_type:, error_details:)
      run.failures.build(klass: error_type, message: error_details.to_json, backtrace: error_details["backtrace"])
    end

    # @return [Update::Warning]
    def record_warning(run, warn_type:, warn_title:, warn_description:)
      run.warnings.build(warn_type: warn_type, warn_title: warn_title, warn_description: warn_description)
    end

    # @return [void]
    def record_ecosystem_versions(run, payload)
      run.ecosystem_versions = payload
    end

    # @return [void]
    def record_ecosystem_meta(run, payload)
      run.ecosystem_meta = payload
    end

    # @return [void]
    def record_cooldown_meta(run, payload)
      run.cooldown_meta = payload
    end

    # @return [void]
    # :reek:UnusedParameters
    # rubocop:disable Lint/UnusedMethodArgument
    def record_dependency_list(run, dependencies:, dependency_files:)
      run.job.dependency_files = dependency_files
    end
    # rubocop:enable Lint/UnusedMethodArgument

    # @return [void]
    def record_pull_request(run, merge_request_record)
      run.merge_requests << merge_request_record unless run.merge_requests.include?(merge_request_record)
    end

    class Middleware
      def initialize(app, store)
        @app = app
        @store = store
      end

      def call(env)
        RunStore.current = store
        app.call(env)
      ensure
        RunStore.reset_current!
      end

      private

      attr_reader :app, :store
    end

    class << self
      REQUEST_STORE_KEY = :updater_run_store

      # Request-scoped current store, defaulting to the service-mode singleton.
      #
      # @return [Updater::RunStore]
      def current
        RequestStore.store[REQUEST_STORE_KEY] ||= instance
      end

      # @param store [Updater::RunStore]
      # @return [Updater::RunStore]
      def current=(store)
        RequestStore.store[REQUEST_STORE_KEY] = store
      end

      # Process-wide singleton store shared by the standalone rake task and callback server
      #
      # @return [Updater::RunStore]
      def instance
        @instance ||= new
      end

      # @return [void]
      def reset!
        @instance = nil
        reset_current!
      end

      # @return [void]
      def reset_current!
        RequestStore.store.delete(REQUEST_STORE_KEY)
      end
    end

    private

    attr_reader :run

    def next_id
      @sequence += 1
    end

    def failure_details(error)
      { "class" => error.class.name, "message" => error.message, "backtrace" => error.backtrace }
    end
  end
end
