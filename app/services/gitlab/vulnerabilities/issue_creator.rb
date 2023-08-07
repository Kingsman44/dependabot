# frozen_string_literal: true

module Gitlab
  module Vulnerabilities
    class IssueCreator < ApplicationService
      using Rainbow

      VULNERABILITY_SEVERITY_LABELS = {
        "severity:low" => "#00b140",
        "severity:moderate" => "#eee600",
        "severity:high" => "#ed9121",
        "severity:critical" => "#ff0000"
      }.freeze

      # Vulnerability issue creator
      #
      # @param [Project] project
      # @param [Vulnerability] vulnerability
      # @param [Dependabot::DependencyFile] dependency_file
      # @param [Array] assignees
      # @param [Boolean] confidential
      def initialize(project:, vulnerability:, dependency_file:, assignees:, confidential:)
        @project = project
        @vulnerability = vulnerability
        @dependency_file = dependency_file
        @assignees = Gitlab::UserFinder.call(assignees)
        @confidential = confidential
      end

      def call
        return log(:info, "   vulnerability issue already exists: #{issue.web_url.bright}") if issue

        gitlab_issue = gitlab.create_issue(
          project.forked_from_name || project.name,
          vulnerability.summary,
          description: issue_body,
          labels: "security,#{severity_label}",
          confidential: confidential,
          **assignees_option
        )
        log(:info, "  created security vulnerability issue: #{gitlab_issue.web_url.bright}")
        return gitlab_issue if standalone?

        VulnerabilityIssue.create(
          iid: gitlab_issue.iid,
          project: project,
          directory: directory,
          package: vulnerability.package,
          package_ecosystem: vulnerability.package_ecosystem,
          vulnerability: vulnerability,
          web_url: gitlab_issue.web_url
        )
      end

      private

      attr_reader :project, :vulnerability, :dependency_file, :assignees, :confidential, :standalone

      delegate :directory, to: :dependency_file
      delegate :standalone?, to: AppConfig

      # Vulnerability issue template
      #
      # @return [String]
      def issue_body
        IssueTemplate.call(vulnerability, dependency_file)
      end

      # Issue already exists
      #
      # @return [<VulnerabilityIssue, Gitlab::ObjectifiedHash>]
      def issue
        @issue ||= if standalone?
                     gitlab.issues(
                       project.forked_from_name || project.name,
                       labels: "security,#{severity_label}",
                       search: vulnerability.summary
                     ).tap { |issues| issues.empty? ? nil : issues.first }
                   else
                     project.vulnerability_issues.find_by(
                       directory: directory,
                       vulnerability: vulnerability
                     )
                   end
      rescue Mongoid::Errors::DocumentNotFound
        nil
      end

      # Assignees option
      #
      # @return [Hash]
      def assignees_option
        return {} unless assignees

        assignees.size == 1 ? { assignee_id: assignees.first } : { assignee_ids: assignees }
      end

      # Severity label
      #
      # @return [String]
      def severity_label
        "severity:#{vulnerability.severity.downcase}".tap do |label|
          LabelCreator.call(
            project_name: project.forked_from_name || project.name,
            name: label,
            color: VULNERABILITY_SEVERITY_LABELS[label]
          )
        end
      end
    end
  end
end
