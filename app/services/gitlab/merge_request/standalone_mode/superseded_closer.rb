# frozen_string_literal: true

module Gitlab
  module MergeRequest
    module StandaloneMode
      module SupersededCloser
        private

        # Superseded open merge requests fetched from GitLab
        #
        # @return [Array<Gitlab::ObjectifiedHash>]
        def superseded_merge_requests
          gitlab.merge_requests(project.name, **merge_request_filters)
                .select { |merge_request| title_matches?(merge_request) }
        rescue Gitlab::Error::Error => e
          log_error(e, message_prefix: "Failed to fetch superseded merge requests for #{project.name}")
          []
        end

        # GitLab filters matching the v6 superseded MR lookup
        #
        # @return [Hash]
        def merge_request_filters
          {
            state: "opened",
            scope: "created_by_me",
            in: "title",
            search: change.dependency_group_name || change.main_dependency,
            created_before: replacement_created_at
          }.compact
        end

        # Created time of the replacement merge request
        #
        # @return [Time, nil]
        def replacement_created_at
          new_merge_request.created_at
        end

        # Whether a GitLab merge request title matches the current dependency update
        #
        # @param merge_request [Gitlab::ObjectifiedHash]
        # @return [Boolean]
        def title_matches?(merge_request)
          return false if merge_request.iid == new_merge_request.iid

          dependency_title_match?(merge_request.title)
        end

        # Check whether a title matches the dependency and changed directory scope
        #
        # @param title [String]
        # @return [Boolean]
        def dependency_title_match?(title)
          return false unless title

          title.match?(Regexp.new("[Bb]ump #{dependency_title_pattern}"))
        end

        # @return [String]
        def dependency_title_pattern
          group_name = change.dependency_group_name
          return ".*#{Regexp.escape(group_name)}" if group_name

          pattern = "#{Regexp.escape(change.main_dependency)}(?=[, ]|$)"
          return pattern if change.changed_directories.include?("/")

          "#{pattern}.*(in (the )?(#{changed_directory_pattern}))$"
        end

        # @return [String]
        def changed_directory_pattern
          change.changed_directories
                .map { |directory| Regexp.escape(directory) }
                .join("|")
        end

        # GitLab merge requests are closed remotely through branch deletion and audit comment only
        #
        # @return [void]
        def persist_close(_merge_request); end
      end
    end
  end
end
