# frozen_string_literal: true

module Update
  module PostUpdate
    class ObsoleteMergeRequestCleanup < ApplicationService
      QUALIFYING_OUTCOMES = %i[current removed].freeze
      INCONCLUSIVE = :inconclusive

      # @param update_job [Update::Job]
      def initialize(update_job:)
        @update_job = update_job
      end

      # @return [void]
      def call
        if dependencies.empty?
          log(:warn, "Skipping obsolete merge request cleanup because the dependency snapshot is empty")
          return
        end

        open_merge_requests.find_each { |merge_request| close_if_obsolete(merge_request) }
      end

      private

      attr_reader :update_job

      # @return [Array<Hash>]
      def dependencies
        @dependencies ||= Array(update_job.dependencies)
      end

      # @return [ActiveRecord::Relation<MergeRequest>]
      def open_merge_requests
        update_job.merge_requests.where(state: "opened")
      end

      # @return [Dependabot::DependencyVersionIndex]
      def version_index
        @version_index ||= Dependabot::DependencyVersionIndex.new(
          dependencies: dependencies,
          package_manager: update_job.config_entry.fetch(:package_manager)
        )
      end

      # @param merge_request [MergeRequest]
      # @return [void]
      def close_if_obsolete(merge_request)
        reason = obsolete_reason(merge_request)
        return unless reason

        Gitlab::MergeRequest::ObsoleteCloser.call(merge_request: merge_request, reason: reason)
      end

      # @param merge_request [MergeRequest]
      # @return [Symbol, nil]
      def obsolete_reason(merge_request)
        outcomes = comparison_outcomes(merge_request)
        return unless outcomes.any? && outcomes.all? { |outcome| QUALIFYING_OUTCOMES.include?(outcome) }

        outcomes.uniq.one? ? outcomes.first : :mixed
      rescue Dependabot::DependencyVersionIndex::ComparisonError => e
        log_error(e, message_prefix: "Unable to compare dependencies for merge request !#{merge_request.iid}")
        nil
      end

      # @param merge_request [MergeRequest]
      # @return [Array<Symbol>]
      def comparison_outcomes(merge_request)
        changes = target_changes(merge_request)
        return [INCONCLUSIVE] if changes.empty?

        changes.flat_map { |change| version_index.outcomes_for(change) }
      end

      # @param merge_request [MergeRequest]
      # @return [Array<Hash>]
      def target_changes(merge_request)
        changes = Array(merge_request.dependency_changes)
        return changes if merge_request.dependency_group_name.present?

        [main_dependency_change(merge_request, changes.first)].compact
      end

      # @param merge_request [MergeRequest]
      # @param change [Hash, nil]
      # @return [Hash, nil]
      def main_dependency_change(merge_request, change)
        valid = change.is_a?(Hash) && version_index.same_package?(change["name"], merge_request.main_dependency)
        return change if valid

        log(:warn, "Unable to resolve main dependency change for merge request !#{merge_request.iid}")
        nil
      end
    end
  end
end
