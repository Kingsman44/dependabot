# frozen_string_literal: true

module Update
  # Dependency update job
  #
  # @!attribute id
  #   @return [Integer]
  # @!attribute created_at
  #   @return [DateTime]
  # @!attribute updated_at
  #   @return [DateTime]
  # @!attribute cron
  #   @return [String]
  # @!attribute dependency_files
  #   @return [Array<String>]
  # @!attribute directory
  #   @return [String]
  # @!attribute enabled
  #   @return [Boolean]
  # @!attribute name
  #   @return [String]
  # @!attribute package_ecosystem
  #   @return [String]
  # @!attribute project_id
  #   @return [Integer]
  # @!attribute project
  #   @return [Project]
  # @!attribute runs
  #   @return [Array<Update::Run>]
  class Job < ApplicationRecord
    self.table_name = "update_jobs"

    array_attribute :dependency_files, :string, default: []

    belongs_to :project

    has_many :runs, class_name: "Update::Run", dependent: :destroy, foreign_key: "update_job_id", inverse_of: :job

    validates! :name, presence: true, uniqueness: { message: "'%<value>s' has already been taken" }
    validates! :cron, presence: true

    before_save :calculate_next_run

    # Last run of the job
    #
    # @return [Run]
    def last_run
      @last_run ||= runs.last
    end

    # Last run of the job
    #
    # @return [DateTime]
    def last_executed
      last_run&.created_at
    end

    # Last finished run of the job
    #
    # @return [DateTime]
    def last_finished
      last_run&.finished_at
    end

    # Last run duration in seconds
    #
    # @return [Integer]
    def last_runtime
      return 0 unless last_executed && last_finished

      (last_finished.to_time - last_executed.to_time).to_i
    end

    # Last update run status
    #
    # @return [String]
    def last_run_status
      last_run&.status
    end

    # Truncated failures of last run
    #
    # @return [String]
    def last_failures
      return if last_run&.failures.blank?

      last_run
        .failures
        .map { |failure| "- #{failure.message.truncate(100)}" }
        .join("\n")
    end

    # Update next_run timestamp
    #
    # @return [void]
    def calculate_next_run
      return unless next_run_at.nil? || (cron_changed? && !new_record?)

      self.next_run_at = Cron::NextRunCalculator.call(cron)
    end
  end
end
