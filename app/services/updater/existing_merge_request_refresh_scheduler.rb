# frozen_string_literal: true

module Updater
  # Enqueue targeted upstream refresh runs for merge requests that are open at cycle start.
  class ExistingMergeRequestRefreshScheduler < ApplicationService
    # @param [Update::Job] update_job
    def initialize(update_job:)
      @update_job = update_job
    end

    # @return [void]
    def call
      return log(:info, "No open merge requests to refresh") if open_merge_requests.empty?

      enqueue_ungrouped_refresh if ungrouped_merge_requests.any?
      grouped_refreshes.each { |refresh| enqueue_grouped_refresh(refresh) }
    end

    private

    attr_reader :update_job

    # @return [ActiveRecord::Relation<MergeRequest>]
    def open_merge_requests
      @open_merge_requests ||= update_job
                               .merge_requests
                               .includes(:vulnerabilities)
                               .where(state: "opened")
                               .order(:created_at)
    end

    # @return [ActiveRecord::Relation<MergeRequest>]
    def ungrouped_merge_requests
      @ungrouped_merge_requests ||= open_merge_requests.where(dependency_group_name: nil)
    end

    # @return [Array<Hash>]
    def grouped_refreshes
      @grouped_refreshes ||= open_merge_requests.where.not(dependency_group_name: nil).to_a
                                                .group_by(&:dependency_group_name)
                                                .values
                                                .map { |merge_requests| grouped_refresh_attrs(merge_requests) }
    end

    # @param merge_requests [Array<MergeRequest>]
    # @return [Hash]
    def grouped_refresh_attrs(merge_requests)
      {
        dependency_group_name: merge_requests.first.dependency_group_name,
        dependency_names: merge_requests.flat_map(&:dependency_names).uniq,
        security_updates_only: merge_requests.any? { |merge_request| merge_request.vulnerabilities.any? }
      }
    end

    # @return [void]
    def enqueue_ungrouped_refresh
      UpdateRunnerJob.perform_later(
        update_job.id,
        name: Update::Run::MERGE_REQUEST_REFRESH,
        dependency_names: ungrouped_merge_requests.flat_map(&:dependency_names).uniq,
        updating_pull_request: true,
        security_updates_only: false
      )
    end

    # @param refresh [Hash]
    # @return [void]
    def enqueue_grouped_refresh(refresh)
      UpdateRunnerJob.perform_later(
        update_job.id,
        name: Update::Run::GROUPED_MERGE_REQUEST_REFRESH,
        dependency_names: refresh.fetch(:dependency_names),
        dependency_group_to_refresh: refresh.fetch(:dependency_group_name),
        updating_pull_request: true,
        security_updates_only: false
      )
    end
  end
end
