# frozen_string_literal: true

module Gitlab
  module Vulnerabilities
    class IssueCreator < ApplicationService
      include StandaloneModeConcern

      using Rainbow

      include Helpers

      # :reek:ControlParameter

      # Vulnerability issue creator
      #
      # @param [Update::Job] update_job
      # @param [Vulnerability] vulnerability
      # @param [Gitlab::Vulnerabilities::ErrorContext] dependency_context
      # @param [Array] assignees
      # @param [Boolean] confidential
      # @param [Array] custom_labels
      def initialize(
        update_job:,
        vulnerability:,
        dependency_context:,
        assignees:,
        confidential:,
        custom_labels:
      )
        @update_job = update_job
        @vulnerability = vulnerability
        @dependency_context = dependency_context
        @assignees = assignees
        @confidential = confidential
        @custom_labels = custom_labels || []
      end

      def call
        return if issue

        gitlab_issue = create_gitlab_issue
        return unless gitlab_issue

        persist_vulnerability_issue(gitlab_issue)
      end

      private

      attr_reader :update_job,
                  :vulnerability,
                  :dependency_context,
                  :assignees,
                  :confidential,
                  :custom_labels

      delegate :project, :package_ecosystem, to: :update_job

      # Project name for issue creation
      #
      # @return [String]
      def project_name
        @project_name ||= project.name
      end

      # Assignee id's
      #
      # @return [Array]
      def assignee_ids
        @assignee_ids ||= UserFinder.find(assignees)
      end

      # Vulnerability severity
      #
      # @return [String]
      def severity
        @severity ||= vulnerability.severity
      end

      # Vulnerability issue template
      #
      # @return [String]
      def issue_body
        IssueTemplate.call(vulnerability, dependency_context)
      end

      # Existing vulnerability issue
      #
      # @return [VulnerabilityIssue, nil]
      def issue
        update_job.vulnerability_issues.find_by(vulnerability: vulnerability, status: "opened")
      end

      # Assignees option
      #
      # @return [Hash]
      def assignees_option
        return {} unless assignee_ids

        assignee_ids.size == 1 ? { assignee_id: assignee_ids.first } : { assignee_ids: assignee_ids }
      end

      # Issue labels
      #
      # @return [String]
      def issue_labels
        @issue_labels ||= ["security", "severity:#{severity.downcase}"]
                          .filter_map { |label| create_vulnerability_label(project_name, label) }
                          .then { |labels| labels + custom_labels }
                          .uniq
                          .join(",")
      end

      # Create a new vulnerability issue
      #
      # @return [Gitlab::ObjectifiedHash]
      def create_gitlab_issue
        gitlab.create_issue(
          project_name,
          vulnerability.summary,
          description: issue_body,
          labels: issue_labels,
          confidential: confidential,
          **assignees_option
        )
      end

      # Persist vulnerability issue
      #
      # @param gitlab_issue [Gitlab::ObjectifiedHash]
      # @return [VulnerabilityIssue]
      def persist_vulnerability_issue(gitlab_issue)
        update_job.vulnerability_issues.create(
          iid: gitlab_issue.iid,
          project: project,
          package: vulnerability.package,
          package_ecosystem: package_ecosystem,
          vulnerability: vulnerability,
          web_url: gitlab_issue.web_url,
          severity: severity
        )
      end
    end
  end
end
