# frozen_string_literal: true

module Dependabot
  module Job
    module StandaloneMode
      module Creator
        private

        delegate :project, to: :context

        def package_manager_label
          @package_manager_label ||= Dependabot::PullRequestCreator::Labeler
                                     .label_details_for_package_manager(config_entry.fetch(:package_manager))
                                     .fetch(:name)
        end

        def open_merge_request_count
          init_gitlab(project)

          gitlab.merge_requests(project.name, **merge_request_filters).count do |merge_request|
            title_match?(merge_request)
          end
        rescue Gitlab::Error::Error => e
          log_error(e, message_prefix: "Failed to fetch open merge requests for #{project.name}")
          0
        end

        def merge_request_filters
          filters = { state: "opened", scope: "created_by_me", in: "title", search: "Bump" }
          labels = if run.security_updates_only?
                     { labels: [package_manager_label, "security"].join(",") }
                   else
                     { labels: package_manager_label, not: { labels: "security" } }
                   end

          filters.merge(labels)
        end

        def title_match?(merge_request)
          return false if merge_request.title.blank?

          merge_request.title.match?(Regexp.new("[Bb]ump #{merge_request_title_pattern}"))
        end

        def merge_request_title_pattern
          directories = Dependabot::DirectoryScope.from_config(config_entry).to_a
          return ".+" if broad_directory_scope?(directories)

          escaped = directories.map { |directory| Regexp.escape(directory) }.join("|")
          ".*(in (the )?(#{escaped}))$"
        end

        # @param directories [Array<String>]
        # @return [Boolean]
        def broad_directory_scope?(directories)
          directories.include?("/") || directories.any? { |directory| ConfigHelper.glob?(directory) }
        end
      end
    end
  end
end
