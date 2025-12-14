# frozen_string_literal: true

module Github
  module Vulnerabilities
    class UpdateJobCreator < ApplicationService
      JOB_NAME = "Vulnerability database update"
      JOB_CLASS = SecurityVulnerabilityUpdateJob

      def call
        if CredentialsConfig.github_access_token
          log(:info, "GitHub access token configured - vulnerability database updates enabled")
          # TODO: Set up recurring task via Solid Queue recurring tasks configuration
          # For now, the job can be triggered manually via SecurityVulnerabilityUpdateJob.perform_later
        else
          log(:warn, "GitHub access token missing, security vulnerability integration will be disabled")
        end
      end
    end
  end
end
