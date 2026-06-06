# frozen_string_literal: true

module Update
  # Dependency update run
  #
  # @!attribute id
  #   @return [Integer]
  # @!attribute created_at
  #   @return [DateTime]
  # @!attribute updated_at
  #   @return [DateTime]
  # @!attribute finished_at
  #   @return [DateTime]
  # @!attribute status
  #   @return [String]
  # @!attribute update_job_id
  #   @return [Integer]
  # @!attribute job
  #   @return [Update::Job]
  # @!attribute log_entries
  #   @return [Array<LogEntry>]
  # @!attribute failures
  #   @return [Array<Failure>]
  # @!attribute merge_requests
  #   @return [Array<MergeRequest>]
  #
  # :reek:TooManyConstants
  class Run < ApplicationRecord
    SUCCESS = "success"
    FAILED = "failed"
    WARNING = "warning"
    RUNNING = "running"
    SYSTEM_FAILURE = "system_failure"

    STATUSES = {
      running: RUNNING,
      success: SUCCESS,
      failed: FAILED,
      warning: WARNING,
      system_failure: SYSTEM_FAILURE
    }.freeze

    encrypts :job_token, deterministic: false

    array_attribute :dependency_names, :string, default: []

    # Explicit type lets the status enum resolve under the NullDB adapter (standalone mode),
    # where columns carry no backing SQL type.
    attribute :status, :string

    has_many :log_entries, dependent: :destroy, foreign_key: :update_run_id, inverse_of: :run
    has_many :failures, dependent: :destroy, foreign_key: :update_run_id, inverse_of: :run
    has_many :warnings, dependent: :destroy, foreign_key: :update_run_id, inverse_of: :run
    belongs_to :job, foreign_key: :update_job_id, inverse_of: :runs

    has_and_belongs_to_many :merge_requests,
                            join_table: :update_runs_merge_requests,
                            foreign_key: :update_run_id

    enum :status, STATUSES, validate: true

    # Persist log entries
    #
    # @param [Array<Hash>] logs
    # @return [void]
    def save_log_entries!(logs)
      log_entries.create!(logs.map { |entry| { **entry, run: self } })
    end

    # Persist job errors
    #
    # @param [Array<Hash>] errors
    # @return [void]
    def save_errors!(errors)
      failures.create!(errors.map { |entry| { **entry, run: self } })
    end
  end
end
