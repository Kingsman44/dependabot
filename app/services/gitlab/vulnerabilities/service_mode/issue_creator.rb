# frozen_string_literal: true

module Gitlab
  module Vulnerabilities
    module ServiceMode
      module IssueCreator
        def call
          gitlab_issue = super
          return unless gitlab_issue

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

        # Existing vulnerability issue
        #
        # @return [VulnerabilityIssue, nil]
        def issue
          project.vulnerability_issues.find_by(
            directory: directory,
            vulnerability: vulnerability,
            status: "opened"
          )
        rescue ActiveRecord::RecordNotFound
          nil
        end
      end
    end
  end
end
