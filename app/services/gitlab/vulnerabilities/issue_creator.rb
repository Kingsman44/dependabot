# frozen_string_literal: true

module Gitlab
  module Vulnerabilities
    class IssueCreator < ApplicationService
      using Rainbow

      include Helpers

      # :reek:ControlParameter

      # Vulnerability issue creator
      #
      # @param [Project] project
      # @param [Vulnerability] vulnerability
      # @param [Dependabot::DependencyFile] dependency_file
      # @param [Array] assignees
      # @param [Boolean] confidential
      # @param [Array] custom_labels
      # @param [Array] package_ecosystem
      def initialize(
        project:,
        vulnerability:,
        dependency_file:,
        assignees:,
        confidential:,
        custom_labels:,
        package_ecosystem:
      )
        @project = project
        @vulnerability = vulnerability
        @dependency_file = dependency_file
        @assignees = assignees
        @confidential = confidential
        @custom_labels = custom_labels || []
        @package_ecosystem = package_ecosystem
      end

      def call
        return log(:info, "  vulnerability issue already exists: #{issue.web_url.bright}") if issue

        gitlab_issue = gitlab.create_issue(
          project_name,
          vulnerability.summary,
          description: issue_body,
          labels: issue_labels,
          confidential: confidential,
          **assignees_option
        )
        log(:info, "  created issue for vulnerabilities #{vulnerability.identifiers}: #{gitlab_issue.web_url.bright}")
        return gitlab_issue if standalone?

        VulnerabilityIssue.create(
          iid: gitlab_issue.iid,
          project: project,
          directory: directory,
          package: vulnerability.package,
          package_ecosystem: package_ecosystem,
          vulnerability: vulnerability,
          web_url: gitlab_issue.web_url,
          severity: severity
        )
      end

      private

      attr_reader :project,
                  :vulnerability,
                  :dependency_file,
                  :assignees,
                  :confidential,
                  :custom_labels,
                  :package_ecosystem

      delegate :directory, to: :dependency_file
      delegate :standalone?, to: AppConfig

      # Project name for issue creation
      #
      # @return [String]
      def project_name
        @project_name ||= project.forked_from_name || project.name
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
        IssueTemplate.call(vulnerability, dependency_file)
      end

      # Existing vulnerability issue
      #
      # @return [<VulnerabilityIssue, Gitlab::ObjectifiedHash>]
      def issue
        @issue ||= if standalone?
                     gitlab.issues(
                       project_name,
                       labels: issue_labels,
                       search: vulnerability.summary,
                       state: "opened"
                     ).first
                   else
                     project.vulnerability_issues.find_by(
                       directory: directory,
                       vulnerability: vulnerability,
                       status: "opened"
                     )
                   end
      rescue ActiveRecord::RecordNotFound
        nil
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
    end
  end
end
