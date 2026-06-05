# frozen_string_literal: true

module Gitlab
  module Mr
    class Close < ApplicationService
      def initialize(project:, change:, run:, **)
        @project = project
        @change = change
        @run = run
      end

      def call
        return merge_request if merge_request.state == "closed"

        gitlab.update_merge_request(
          merge_request.target_project_id || project.name,
          merge_request.iid,
          state_event: "close"
        )
        Gitlab::BranchRemover.call(project.name, merge_request.branch)
        merge_request.close
        merge_request
      end

      private

      attr_reader :project, :change, :run

      def merge_request
        @merge_request ||= find_merge_request || raise(ApiError, "Merge request not found")
      end

      def find_merge_request
        relation = project.merge_requests.where(update_job_id: run.job.id)
        return relation.find_by(dependency_group_name: change.dependency_group_name) if change.grouped?

        relation.find_by(main_dependency: change.main_dependency)
      end
    end
  end
end
