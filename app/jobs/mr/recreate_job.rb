# frozen_string_literal: true

module Mr
  # Recreate merge request
  #
  class RecreateJob < ApplicationJob
    include MrJobConcern

    using Rainbow

    self.good_job_labels = ["mr_recreate"]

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

      init_gitlab
      recreate_mr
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

      Dependencies::UpdateRunnerJob.perform_later(update_job.id, **refresh_args)
      reply_status(":white_check_mark: `dependabot-gitlab` queued merge request recreation.")
    rescue StandardError => e
      reply_status(":x: `dependabot-gitlab` failed to recreate merge request. :x:\n\n```\n#{e}\n```")
      raise(e)
    end

    # Update job owning the merge request
    #
    # @return [Update::Job]
    def update_job
      @update_job ||= mr.job || orphaned_update_job
    end

    # @return [Update::Job]
    def orphaned_update_job
      project.update_job_covering(
        package_ecosystem: package_ecosystem,
        changed_directories: changed_directories,
        name: config_name
      ) || raise(ActiveRecord::RecordNotFound, "No update job covers #{changed_directories}")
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
