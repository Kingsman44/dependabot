# frozen_string_literal: true

module Mr
  # Recreate merge request
  #
  class RecreateJob < ApplicationJob
    include MrJobConcern

    using Rainbow

    queue_as :high

    discard_on StandardError

    # Perform merge request recreation
    #
    # @param [String] project_name
    # @param [Number] mr_iid
    # @param [String] discussion_id
    # @return [void]
    def perform(project_name, mr_iid, discussion_id = nil)
      @project_name = project_name
      @mr_iid = mr_iid
      @discussion_id = discussion_id

      run_within_context({ job: "mr-update", project: project_name, mr: "!#{mr_iid}" }) do
        init_gitlab

        recreate_mr
      end
    end

    private

    attr_reader :discussion_id

    # Recreate merge request
    #
    # @return [void]
    def recreate_mr
      log(:info, "Recreating merge request #{web_url.bright}".strip)
      reply_status(<<~MSG.strip)
        :warning: `dependabot-gitlab` is recreating merge request. All changes will be overwritten! :warning:
      MSG

      UpdateRunnerJob.perform_later(update_job.id, **refresh_args)
      reply_status(":white_check_mark: `dependabot-gitlab` queued merge request recreation.")
    rescue StandardError => e
      reply_status(":x: `dependabot-gitlab` failed to recreate merge request. :x:\n\n```\n#{e}\n```")
      raise(e)
    end

    # Update job owning the merge request
    #
    # @return [Update::Job]
    def update_job
      @update_job ||= mr.job || project.update_jobs.find_by!(
        package_ecosystem: package_ecosystem,
        directory: directory,
        name: config_name
      )
    end

    # Upstream targeted refresh arguments
    #
    # @return [Hash]
    def refresh_args
      args = { dependency_names: mr.dependency_names, ignore_rules: true }
      return args if mr.dependency_group_name.blank?

      args.merge(dependency_group_to_refresh: mr.dependency_group_name)
    end

    # Add reply when recreate performed via comment command
    #
    # @param [String] message
    # @return [void]
    def reply_status(message)
      return unless discussion_id

      Gitlab::MergeRequest::DiscussionReplier.call(
        project_name: project_name,
        mr_iid: mr_iid,
        discussion_id: discussion_id,
        note: message
      )
    end
  end
end
