# frozen_string_literal: true

module Update
  # Dependency update job
  #
  # @!attribute name
  #   @return [String]
  # @!attribute package_ecosystem
  #   @return [String]
  # @!attribute directory
  #   @return [String]
  # @!attribute cron
  #   @return [String]
  # @!attribute project
  #   @return [Project]
  # @!attribute runs
  #   @return [Array<Update::Run>]
  class Job
    include Mongoid::Document

    field :name, type: String
    field :package_ecosystem, type: String
    field :directory, type: String
    field :cron, type: String
    field :enabled, type: Boolean, default: true
    field :dependency_files, type: Array, default: []

    belongs_to :project

    has_many :runs, class_name: "Update::Run", dependent: :destroy

    validates! :name, presence: true, uniqueness: { message: "'%<value>s' has already been taken" }

    index({ name: 1 }, { unique: true })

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

    class Entity < Grape::Entity
      format_with(:utc) { |dt| dt&.utc }

      expose :id, documentation: { type: String, desc: "Job id" } do |job, _options|
        job.id.to_s
      end
      expose :project_id, documentation: { type: Integer, desc: "Project ID" } do |job, _options|
        job.project.id
      end
      expose :project_name, documentation: { type: String, desc: "Project name" } do |job, _options|
        job.project.name
      end
      expose :name, documentation: { type: String, desc: "Job name" }
      expose :enabled, documentation: { type: "Boolean", desc: "Job enabled" }
      expose :package_ecosystem, documentation: { type: String, desc: "Package ecosystem" }
      expose :directory, documentation: { type: String, desc: "Directory" }
      expose :cron, documentation: { type: String, desc: "Job cron" }
      expose :last_run_status, documentation: { type: String, desc: "Last run status" }
      expose :last_executed, format_with: :utc, documentation: { type: DateTime, desc: "Last executed" }
      expose :last_finished, format_with: :utc, documentation: { type: DateTime, desc: "Last finished" }
      expose :last_failures, documentation: { type: String, desc: "List of last run truncated failure messages" }
      expose :dependency_files, documentation: { type: "Array", desc: "Array of processed dependency files" }

      # Example response hash
      #
      # @return [Hash]
      def self.example_response
        {
          id: "5d5b5c5d5e5f5a5b5c5d5e5f",
          name: "project_name:package_ecosystem:directory",
          package_ecosystem: "npm",
          directory: "/",
          enabled: true,
          cron: "5 0 * * 6 UTC",
          last_run_status: "success",
          last_executed: Time.zone.now,
          last_finished: Time.zone.now,
          last_failures: "- Failure message",
          project_id: 1,
          dependency_files: ["package.json"]
        }
      end
    end
  end
end
