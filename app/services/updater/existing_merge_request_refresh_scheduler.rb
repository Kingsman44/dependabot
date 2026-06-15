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

      ungrouped_merge_requests.each { |mr| enqueue_ungrouped_mr_update(mr) }
      grouped_merge_requests.each { |mr| enqueue_grouped_mr_update(mr) }
    end

    private

    attr_reader :update_job

    # @return [ActiveRecord::Relation<MergeRequest>]
    def open_merge_requests
      @open_merge_requests ||= update_job
                               .merge_requests
                               .where(state: "opened")
                               .order(:created_at)
    end

    # @return [ActiveRecord::Relation<MergeRequest>]
    def ungrouped_merge_requests
      @ungrouped_merge_requests ||= open_merge_requests.where(dependency_group_name: nil)
    end

    # @return [ActiveRecord::Relation<MergeRequest>]
    def grouped_merge_requests
      @grouped_merge_requests ||= open_merge_requests.where.not(dependency_group_name: nil)
    end

    # @return [void]
    def enqueue_ungrouped_mr_update(merge_request)
      UpdateRunnerJob.perform_later(
        update_job.id,
        name: Update::Run::MERGE_REQUEST_UPDATE,
        dependency_names: merge_request.dependency_names,
        target_merge_request_id: merge_request.id,
        security_updates_only: merge_request.security_update
      )
    end

    # @param merge_request [MergeRequest]
    # @return [void]
    def enqueue_grouped_mr_update(merge_request)
      UpdateRunnerJob.perform_later(
        update_job.id,
        name: Update::Run::GROUPED_MERGE_REQUEST_UPDATE,
        dependency_names: merge_request.dependency_names,
        dependency_group_to_refresh: merge_request.dependency_group_name,
        target_merge_request_id: merge_request.id,
        security_updates_only: merge_request.security_update
      )
    end
  end
end
