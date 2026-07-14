# frozen_string_literal: true

module Gitlab
  module MergeRequest
    module StandaloneMode
      module Updater
        private

        # Record the affected merge request
        #
        # @return [MergeRequest]
        def record_affected_mr!
          persist_mr.tap do |merge_request_record|
            run.record_pull_request!(merge_request_record, action: Update::MergeRequestResult::UPDATED)
          end
        end

        # Create existing mr for association creation
        #
        # @return [MergeRequest]
        def persist_mr
          ::MergeRequest.create!({
            project: project,
            job: run.job,
            id: merge_request.id,
            iid: merge_request.iid,
            web_url: merge_request.web_url,
            package_ecosystem: config_entry[:package_ecosystem],
            changed_directories: change.changed_directories,
            state: "opened",
            security_update: run.security_updates_only,
            config_name: config_entry[:name],
            vulnerabilities: mr_context.vulnerabilities,
            update_from: change.previous_versions,
            update_to: change.current_versions,
            main_dependency: change.main_dependency,
            branch: merge_request.source_branch,
            target_branch: merge_request.target_branch,
            dependency_group_name: change.dependency_group_name,
            dependency_changes: change.dependencies
          })
        end
      end
    end
  end
end
