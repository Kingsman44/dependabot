# frozen_string_literal: true

module Entities
  module Update
    class Job < Grape::Entity
      format_with(:utc) { |dt| dt&.utc }

      expose :id, documentation: { type: String, desc: "Job id" } do |job, _options|
        job.id.to_s
      end
      expose :project_id, documentation: { type: Integer, desc: "Project ID" } do |job, _options|
        job.project.project_id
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
