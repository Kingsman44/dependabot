# frozen_string_literal: true

module Updater
  # Enqueue targeted upstream refresh runs for grouped merge requests.
  class GroupedRefreshScheduler < ApplicationService
    # @param [Update::Job] update_job
    # @param [Array<Hash>] refreshes
    def initialize(update_job:, refreshes: self.class.refreshes_for(update_job))
      @update_job = update_job
      @refreshes = refreshes
    end

    class << self
      # @return [Array<Hash>]
      def refreshes_for(update_job)
        update_job.merge_requests
                  .where(state: "opened")
                  .where.not(dependency_group_name: [nil, ""])
                  .to_a
                  .group_by(&:dependency_group_name)
                  .values
                  .map { |merge_requests| refresh_attrs(merge_requests.first) }
      end

      private

      # @param merge_request [MergeRequest]
      # @return [Hash]
      def refresh_attrs(merge_request)
        {
          "dependency_group_name" => merge_request.dependency_group_name,
          "dependency_names" => merge_request.dependency_names
        }
      end
    end

    # @return [void]
    def call
      refreshes.each do |refresh|
        UpdateRunnerJob.perform_later(
          update_job.id,
          dependency_names: refresh.fetch("dependency_names"),
          dependency_group_to_refresh: refresh.fetch("dependency_group_name")
        )
      end
    end

    private

    attr_reader :update_job, :refreshes
  end
end
