# frozen_string_literal: true

module Update
  # Dependency update run
  #
  # @!attribute id
  #   @return [Integer]
  # @!attribute base_commit_sha
  #   @return [String]
  # @!attribute cooldown_meta
  #   @return [Hash]
  # @!attribute created_at
  #   @return [DateTime]
  # @!attribute updated_at
  #   @return [DateTime]
  # @!attribute dependency_group_to_refresh
  #   @return [String]
  # @!attribute dependency_names
  #   @return [Array<String>]
  # @!attribute ecosystem_meta
  #   @return [Hash]
  # @!attribute ecosystem_versions
  #   @return [Hash]
  # @!attribute finished_at
  #   @return [DateTime]
  # @!attribute ignore_rules
  #   @return [Boolean]
  # @!attribute job_token
  #   @return [String]
  # @!attribute status
  #   @return [String]
  # @!attribute name
  #   @return [String]
  # @!attribute merge_request_budget
  #   @return [Integer]
  # @!attribute security_updates_only
  #   @return [Boolean]
  # @!attribute update_job_id
  #   @return [Integer]
  # @!attribute target_merge_request_id
  #   @return [Integer]
  # @!attribute updater_finished
  #   @return [Boolean]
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

    MERGE_REQUEST_UPDATE = "merge_request_update"
    GROUPED_MERGE_REQUEST_UPDATE = "grouped_merge_request_update"
    VERSION_UPDATE = "version_update"
    SECURITY_UPDATE = "security_update"

    MERGE_REQUEST_UPDATE_NAMES = [MERGE_REQUEST_UPDATE, GROUPED_MERGE_REQUEST_UPDATE].freeze

    STATUSES = {
      running: RUNNING,
      success: SUCCESS,
      failed: FAILED,
      warning: WARNING
    }.freeze

    encrypts :job_token, deterministic: false

    array_attribute :dependency_names, :string, default: []

    # Explicit type keeps enum behavior stable when standalone uses SQLite JSON-backed attributes.
    attribute :name, :string, default: VERSION_UPDATE
    attribute :status, :string

    has_many :log_entries, dependent: :destroy, foreign_key: :update_run_id, inverse_of: :run
    has_many :failures, dependent: :destroy, foreign_key: :update_run_id, inverse_of: :run
    has_many :warnings, dependent: :destroy, foreign_key: :update_run_id, inverse_of: :run
    belongs_to :job, foreign_key: :update_job_id, inverse_of: :runs
    belongs_to :target_merge_request, class_name: "MergeRequest", optional: true

    has_many :merge_request_results,
             class_name: "Update::MergeRequestResult",
             dependent: :delete_all,
             foreign_key: :update_run_id,
             inverse_of: :run
    has_many :merge_requests, through: :merge_request_results

    enum :status, STATUSES, validate: true

    before_create :generate_job_token

    # Generate new run job token
    #
    # @return [String]
    def generate_job_token
      self.job_token ||= new_job_token
    end

    # Update run has failed
    #
    # @return [Boolean]
    def failed?
      status == FAILED
    end

    # Update run targets an existing merge request
    #
    # @return [Boolean]
    def updating_pull_request?
      MERGE_REQUEST_UPDATE_NAMES.include?(name)
    end

    # @param [String] base_commit_sha
    # @param [String] status
    # @return [void]
    def finalize!
      run_status = if failures.any?
                     FAILED
                   elsif warnings.any?
                     WARNING
                   else
                     SUCCESS
                   end

      assign_attributes(status: run_status, finished_at: Time.zone.now, job_token: nil)
      persist_record!
    end

    # Persist log entries
    #
    # @param [Array<Hash>] logs
    # @return [void]
    def save_log_entries!(logs)
      log_entries.create!(logs.map { |entry| { **entry, run: self } })
    end

    # @return [Boolean]
    def verify_token(token)
      return false if job_token.blank? || token.blank?

      ActiveSupport::SecurityUtils.secure_compare(job_token, token)
    end

    # @param [String] error_type
    # @param [Hash, StandardError] error_details
    # @param [String] raw_details
    # @return [Update::Failure]
    def record_failure!(error_type, error_details:, raw_details: nil)
      details = error_details.is_a?(StandardError) ? failure_details(error_details) : error_details

      failures
        .build(**details, raw_details: raw_details, error_type: error_type)
        .tap { |failure| persist_record!(failure) }
    end

    # @param [String] warn_type
    # @param [String] warn_title
    # @param [String] warn_description
    # @return [Update::Warning]
    def record_warning!(warn_type:, warn_title:, warn_description:)
      warnings
        .build(warn_type: warn_type, warn_title: warn_title, warn_description: warn_description)
        .tap { |warning| persist_record!(warning) }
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
    # @param [String] action
    # @return [Update::MergeRequestResult]
    def record_pull_request!(merge_request, action:)
      result = merge_request_results.find_or_initialize_by(merge_request: merge_request)
      result.update!(action: action)
      result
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
      {
        klass: error.class.name,
        message: error.message,
        backtrace: error.backtrace&.join("\n") || ""
      }
    end
  end
end
