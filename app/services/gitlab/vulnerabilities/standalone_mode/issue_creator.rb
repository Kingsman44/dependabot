# frozen_string_literal: true

module Gitlab
  module Vulnerabilities
    module StandaloneMode
      module IssueCreator
        def call
          return if issue

          create_gitlab_issue
        end

        private

        # Existing vulnerability issue
        #
        # @return [Gitlab::ObjectifiedHash, nil]
        def issue
          gitlab.issues(
            project_name,
            labels: issue_labels,
            search: vulnerability.summary,
            state: "opened"
          ).first
        end
      end
    end
  end
end
