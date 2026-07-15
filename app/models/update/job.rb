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
  # @!attribute dependencies
  #   @return [Array<Hash>]
  # @!attribute dependency_files
  #   @return [Array<String>]
  # @!attribute directories
  #   @return [Array<String>]
  # @!attribute enabled
  #   @return [Boolean]
  # @!attribute last_scheduled_at
  #   @return [DateTime]
  # @!attribute name
  #   @return [String]
  # @!attribute next_run_at
  #   @return [DateTime]
  # @!attribute package_ecosystem
  #   @return [String]
  # @!attribute project_id
  #   @return [Integer]
  # @!attribute project
  #   @return [Project]
  # @!attribute runs
  #   @return [Array<Update::Run>]
  # @!attribute vulnerability_issues
  #   @return [Array<VulnerabilityIssue>]
  # @!attribute merge_requests
  #   @return [Array<MergeRequest>]
  class Job < ApplicationRecord
    class MissingConfigEntryError < StandardError; end

    attribute :dependencies, default: -> { [] }

    array_attribute :dependency_files, :string, default: []
    array_attribute :directories, :string, default: []

    belongs_to :project
    has_many :runs, dependent: :destroy, foreign_key: :update_job_id, inverse_of: :job
    has_many :merge_requests, dependent: :nullify, foreign_key: :update_job_id, inverse_of: :job
    has_many :vulnerability_issues,
             dependent: :destroy,
             foreign_key: :update_job_id,
             inverse_of: :update_job

    validates! :package_ecosystem, :directories, :cron, presence: true

    before_save :calculate_next_run

    def config_entry
      return @config_entry if @config_entry

      filter = { name: name, package_ecosystem: package_ecosystem, directories: directories }.compact
      entry = project.configuration&.entry(**filter)
      return @config_entry = entry if entry

      raise MissingConfigEntryError, "Missing configuration entry for #{filter}"
    end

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

    # Open superseded merge requests
    #
    # @param [Array<String>, nil] changed_directories
    # @param [Integer] mr_iid
    # @return [Array<MergeRequest>, ActiveRecord::Relation]
    def superseded_mrs(mr_iid:, changed_directories: nil, **args)
      candidates = merge_requests.where(state: "opened", **args)
                                 .where.not(iid: mr_iid)
      return candidates unless changed_directories

      candidates.select do |merge_request|
        Dependabot::DirectoryScope.new(merge_request.changed_directories).same?(changed_directories)
      end
    end

    private

    # Update next_run timestamp
    #
    # @return [void]
    def calculate_next_run
      return unless next_run_at.nil? || (cron_changed? && !new_record?)

      self.next_run_at = Cron::NextRunCalculator.call(cron)
    end
  end
end
