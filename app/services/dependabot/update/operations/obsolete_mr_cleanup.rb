# frozen_string_literal: true

module Dependabot
  module Update
    module Operations
      # Obsolete merge request cleanup
      #
      class ObsoleteMrCleanup < ApplicationService
        include ServiceModeConcern
        include Dependabot::MergeRequestHelper

        using Rainbow

        def initialize(project, updated_dependency, directory)
          @project = project
          @dependency = updated_dependency
          @directory = directory
        end

        def call
          return if DependabotConfig.dry_run?
          return unless dependency.up_to_date?

          close_obsolete_mrs
        end

        private

        delegate :name, to: :project, prefix: true
        delegate :name, to: :dependency, prefix: true

        # @return [Project]
        attr_reader :project
        # @return [Dependabot::UpdatedDependency]
        attr_reader :dependency
        # @return [String]
        attr_reader :directory

        # Close obsolete merge requests
        #
        # @return [void]
        def close_obsolete_mrs
          log(:debug, "Checking for obsolete merge requests for #{dependency_name}")
          return log(:debug, "No obsolete merge requests found") if obsolete_mrs.empty?

          log(:info, "Closing obsolete merge requests for #{dependency_name.bright}")
          obsolete_mrs.each { |mr| close_mr(mr) }
        end

        # Find obsolete MRs via GitLab API title search
        #
        # @return [Array<Gitlab::ObjectifiedHash>]
        def obsolete_mrs
          @obsolete_mrs ||= gitlab.merge_requests(
            project_name,
            state: "opened",
            scope: "created_by_me",
            in: "title",
            search: dependency_name
          ).select { |mr| dependency_title_match?(mr.title, dependency_name, directory) }
        end

        # Close merge request
        #
        # @param [Gitlab::ObjectifiedHash] merge_request
        # @return [void]
        def close_mr(merge_request)
          iid = merge_request.iid

          Gitlab::BranchRemover.call(project_name, merge_request.source_branch)
          Gitlab::MergeRequest::Commenter.call(
            project_name,
            iid,
            "This merge request has been closed because the dependency version is up to date."
          )
          log(:info, "  closed obsolete merge request !#{iid}")
        rescue Gitlab::Error::Error => e
          log_error(e, message_prefix: "  failed to close obsolete merge request: !#{iid}")
        end
      end
    end
  end
end
