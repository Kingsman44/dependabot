# frozen_string_literal: true

# :reek:MissingSafeMethod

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
  class Run < ApplicationRecord
    self.table_name = "update_runs"

    SUCCESS = "success"
    FAILED = "failed"
    WARNING = "warning"
    RUNNING = "running"

    has_many :log_entries, class_name: "Update::LogEntry", dependent: :destroy, foreign_key: "update_run_id",
                           inverse_of: :run
    has_many :failures, class_name: "Update::Failure", dependent: :destroy, foreign_key: "update_run_id",
                        inverse_of: :run
    belongs_to :job, class_name: "Update::Job", foreign_key: "update_job_id", inverse_of: :runs

    validates! :status, inclusion: { in: [SUCCESS, FAILED, WARNING, RUNNING] }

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
