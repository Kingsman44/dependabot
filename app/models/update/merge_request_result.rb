# frozen_string_literal: true

module Update
  # Merge request result for an update run
  #
  # @!attribute action
  #   @return [String]
  # @!attribute merge_request_id
  #   @return [Integer]
  # @!attribute update_run_id
  #   @return [Integer]
  # @!attribute run
  #   @return [Update::Run]
  # @!attribute merge_request
  #   @return [MergeRequest]
  class MergeRequestResult < ApplicationRecord
    UNKNOWN = "unknown"
    CREATED = "created"
    UPDATED = "updated"

    ACTIONS = {
      unknown: UNKNOWN,
      created: CREATED,
      updated: UPDATED
    }.freeze

    self.table_name = "update_runs_merge_requests"
    self.primary_key = %i[update_run_id merge_request_id]

    belongs_to :run, class_name: "Update::Run", foreign_key: :update_run_id, inverse_of: :merge_request_results
    belongs_to :merge_request, inverse_of: :update_run_results

    enum :action, ACTIONS, validate: true
  end
end
