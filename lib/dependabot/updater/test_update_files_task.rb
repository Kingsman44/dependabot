# frozen_string_literal: true

require "json"
require "dependabot/updater/api_client"

module Dependabot
  module Updater
    class TestUpdateFilesTask < ApplicationService
      def call
        JSON.parse(File.read(job_path))
        api_client.record_ecosystem_versions(ecosystem_versions: {})
        api_client.update_dependency_list(dependencies: [], dependency_files: [])
        api_client.record_ecosystem_meta(ecosystem_meta: {})
        api_client.mark_as_processed(base_commit_sha: "test-mode-base-commit")
      end

      private

      def job_path
        ENV.fetch("DEPENDABOT_JOB_PATH")
      end

      def api_client
        @api_client ||= ApiClient.call
      end
    end
  end
end
