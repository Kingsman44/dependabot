# frozen_string_literal: true

module Dependabot
  module Job
    class Context
      include ServiceModeConcern

      attr_reader :run

      delegate :project, to: :update_job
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

      # @return [Hash]
      def config_entry
        @config_entry ||= project.configuration.entry(
          name: update_job.name,
          package_ecosystem: update_job.package_ecosystem,
          directory: update_job.directory
        )
      end

      # In service mode, regular update jobs use one config directory. Targeted MR refreshes use the exact
      # dependency directories recorded on the MR so wildcard configs do not expand to unrelated directories.
      #
      # @return [Array]
      def directories
        return target_merge_request_directories if target_merge_request

        [update_job.directory]
      end

      # @return [Array<Dependabot::Credential>]
      def credentials
        Credentials.call(project.gitlab_access_token, metadata: UpdaterConfig.credential_proxy_enabled)
      end

      # rubocop:disable Metrics/MethodLength, Rails/Output

      # @return [Array<Vulnerability>]
      def security_vulnerabilities
        return [] unless security_updates? && UpdaterConfig.github_access_token_configured && advisory_ecosystem

        key = "advisories:#{advisory_ecosystem}"
        store = Rails.cache
        options = store.send(:merged_options, nil)
        path = store.send(:normalize_key, key, options)

        puts store.inspect
        puts path
        puts "exists=#{File.exist?(path)} readable=#{File.readable?(path)} size=#{begin
          File.size?(path)
        rescue StandardError
          nil
        end}"
        puts "hit=#{store.exist?(key)}"

        Rails.cache.fetch("advisories:#{advisory_ecosystem}", expires_in: 1.day) do
          Github::Vulnerabilities::Fetcher.call(advisory_ecosystem).reject(&:withdrawn_at)
        end
      end

      # rubocop:enable Metrics/MethodLength, Rails/Output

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

      # @return [Array<String>]
      def target_merge_request_directories
        dependency_change_directories.presence || [target_merge_request_directory]
      end

      # @return [Array<String>]
      def dependency_change_directories
        Array(target_merge_request.dependency_changes).filter_map { |dependency| dependency["directory"] }.uniq
      end

      # @return [String]
      def target_merge_request_directory
        target_merge_request.dependency_file_dir.presence || target_merge_request.directory || update_job.directory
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
