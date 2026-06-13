# frozen_string_literal: true

module Updater
  # Enqueue targeted upstream refresh runs for currently open grouped merge requests.
  class GroupedRefreshScheduler < ApplicationService
    # @param [Update::Job] update_job
    def initialize(update_job:)
      @update_job = update_job
    end

    # @return [void]
    def call
      refreshes.each do |refresh|
        UpdateRunnerJob.perform_later(
          update_job.id,
          name: Update::Run::GROUPED_MERGE_REQUEST_REFRESH,
          dependency_names: refresh.fetch("dependency_names"),
          dependency_group_to_refresh: refresh.fetch("dependency_group_name"),
          updating_pull_request: true
        )
      end
    end

    private

    attr_reader :update_job

    # @return [Array<Hash>]
    def refreshes
      update_job.merge_requests
                .where(state: "opened")
                .where.not(dependency_group_name: [nil, ""])
                .order(:created_at)
                .to_a
                .group_by(&:dependency_group_name)
                .values
                .map { |merge_requests| refresh_attrs(merge_requests.first) }
    end

    # @param merge_request [MergeRequest]
    # @return [Hash]
    def refresh_attrs(merge_request)
      {
        "dependency_group_name" => merge_request.dependency_group_name,
        "dependency_names" => merge_request.dependency_names
      }
    end
  end
end
