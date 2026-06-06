# frozen_string_literal: true

module Updater
  module ServiceMode
    # ActiveRecord-backed run store overrides used by the service-mode flow
    #
    # Prepended onto {Updater::RunStore} when running in service mode. The in-memory base
    # already assigns/builds against real {Update::Run} objects, so most overrides simply
    # call +super+ and persist the result. Only run creation (no synthetic id) and lookup
    # (database query) diverge entirely.
    #
    # :reek:DataClump
    module RunStore
      # @return [Update::Run]
      def create_run!(
        update_job:,
        dependency_names: [],
        dependency_group_to_refresh: nil,
        ignore_rules: false,
        security_updates_only: false,
        started_at: Time.zone.now
      )
        Update::Run.create!(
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
        Update::Run.includes(:job, :warnings, :failures, :merge_requests).find_by(id: job_id)
      end

      # @return [String]
      def set_token!(run, token)
        super.tap { run.save! }
      end

      # @return [void]
      def finalize_run!(run, base_commit_sha:, status:)
        super
        run.save!
      end

      # @return [Update::Failure]
      def record_failure(run, error_type:, error_details:)
        super.tap(&:save!)
      end

      # @return [Update::Warning]
      def record_warning(run, warn_type:, warn_title:, warn_description:)
        super.tap(&:save!)
      end

      # @return [void]
      def record_ecosystem_versions(run, payload)
        super
        run.save!
      end

      # @return [void]
      def record_ecosystem_meta(run, payload)
        super
        run.save!
      end

      # @return [void]
      def record_cooldown_meta(run, payload)
        super
        run.save!
      end

      # @return [void]
      def record_dependency_list(run, dependencies:, dependency_files:)
        super
        run.job.save!
      end
    end
  end
end
