# frozen_string_literal: true

module Dependabot
  module Job
    class Context
      attr_reader :run

      delegate :project, :package_ecosystem, :config_entry, to: :update_job
      delegate :dependency_names,
               :dependency_group_to_refresh,
               :ignore_rules?,
               :target_merge_request,
               :updating_pull_request?,
               to: :run

      # @param run_id [String, Integer]
      def initialize(run_id:)
        @run = ::Update::Run.includes(:target_merge_request, job: %i[project merge_requests]).find(run_id)
      end

      # @return [Update::Job]
      def update_job
        run.job
      end

      # Targeted refreshes use only directories changed by their merge request.
      #
      # @return [Array<String>]
      def directories
        return target_merge_request.changed_directories if target_merge_request

        update_job.directories
      end

      # @return [Array<Dependabot::Credential>]
      def credentials
        Credentials.call(project.gitlab_access_token, metadata: UpdaterConfig.credential_proxy_enabled)
      end

      # @return [Array<Vulnerability>]
      def security_vulnerabilities
        return [] unless security_updates? && advisory_ecosystem

        Vulnerability.where(advisory_ecosystem: advisory_ecosystem, withdrawn_at: nil).to_a
      end

      # @return [ActiveRecord::Relation<MergeRequest>]
      def existing_pull_requests
        return exact_merge_request_scope if target_ungrouped_merge_request?

        existing_merge_requests.where(dependency_group_name: nil)
      end

      # @return [ActiveRecord::Relation<MergeRequest>]
      def existing_group_pull_requests
        return exact_merge_request_scope if target_grouped_merge_request?

        existing_merge_requests.where.not(dependency_group_name: nil)
      end

      # @return [Boolean]
      def security_updates_only?
        run.security_updates_only
      end

      private

      # @return [Boolean]
      def security_updates?
        config_entry[:security_updates]
      end

      # @return [String, nil]
      def advisory_ecosystem
        @advisory_ecosystem ||= Github::Vulnerabilities::Fetcher::PACKAGE_ECOSYSTEMS[update_job.package_ecosystem]
      end

      # @return [Boolean]
      def target_ungrouped_merge_request?
        target_merge_request.present? && target_merge_request.dependency_group_name.blank?
      end

      # @return [Boolean]
      def target_grouped_merge_request?
        target_merge_request.present? && target_merge_request.dependency_group_name.present?
      end

      # @return [ActiveRecord::Relation<MergeRequest>]
      def exact_merge_request_scope
        ::MergeRequest.where(id: target_merge_request.id, state: "opened")
      end

      # @return [ActiveRecord::Relation<MergeRequest>]
      def existing_merge_requests
        update_job.merge_requests.where(state: "opened")
      end
    end
  end
end
