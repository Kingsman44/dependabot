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

    before_create :generate_job_token

    # Generate new run job token
    #
    # @return [String]
    def generate_job_token
      self.job_token = new_job_token
    end

    # @param [String] base_commit_sha
    # @param [String] status
    # @return [void]
    def finalize!(base_commit_sha:, status:)
      assign_attributes(base_commit_sha: base_commit_sha, status: status, finished_at: Time.zone.now, job_token: nil)
      persist_record!
    end

    # @param [StandardError] error
    # @return [void]
    def fail_with_error!(error)
      record_failure!(error_type: "container_crash", error_details: failure_details(error))
      finalize!(base_commit_sha: base_commit_sha, status: SYSTEM_FAILURE)
    end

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

    # @return [Boolean]
    def verify_token(token)
      return false if job_token.blank? || token.blank?

      ActiveSupport::SecurityUtils.secure_compare(job_token, token)
    end

    # @param [String] error_type
    # @param [Hash] error_details
    # @return [Update::Failure]
    def record_failure!(error_type:, error_details:)
      failures
        .build(klass: error_type, message: error_details.to_json, backtrace: error_details["backtrace"])
        .tap do |failure|
          persist_record!(failure)
        end
    end

    # @param [String] warn_type
    # @param [String] warn_title
    # @param [String] warn_description
    # @return [Update::Warning]
    def record_warning!(warn_type:, warn_title:, warn_description:)
      warnings.build(warn_type: warn_type, warn_title: warn_title, warn_description: warn_description).tap do |warning|
        persist_record!(warning)
      end
    end

    # @param [Hash] payload
    # @return [void]
    def record_ecosystem_versions!(payload)
      update_run_attribute!(:ecosystem_versions, payload)
    end

    # @param [Hash] payload
    # @return [void]
    def record_ecosystem_meta!(payload)
      update_run_attribute!(:ecosystem_meta, payload)
    end

    # @param [Hash] payload
    # @return [void]
    def record_cooldown_meta!(payload)
      update_run_attribute!(:cooldown_meta, payload)
    end

    # @param [MergeRequest] merge_request
    # @return [void]
    def record_pull_request!(merge_request)
      merge_requests << merge_request unless merge_requests.include?(merge_request)
    end

    private

    def new_job_token
      SecureRandom.urlsafe_base64(48)
    end

    def update_run_attribute!(attribute, value)
      public_send("#{attribute}=", value)
      persist_record!
    end

    def persist_record!(record = self)
      record.save! if persisted?
    end

    def failure_details(error)
      { "class" => error.class.name, "message" => error.message, "backtrace" => error.backtrace }
    end
  end
end
