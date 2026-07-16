# frozen_string_literal: true

# :reek:RepeatedConditional

module State
  # Sync all open merge request state
  #
  class MergeRequestSyncJob < ApplicationJob
    self.good_job_labels = ["merge_request_sync"]

    queue_as :high

    discard_on StandardError

    def perform(project_id, job_id = nil)
      @project = find_project(id: project_id, raise_on_missing: true)

      log(
        :info,
        "Triggering merge request synchronization for project #{@project.name} #{" and job ##{job_id}" if job_id}..."
      )

      mrs = @project.merge_requests.where({ state: "opened", update_job_id: job_id }.compact)
      return log(:info, "No open merge requests found for synchronization") if mrs.empty?

      log(:info, "Found #{mrs.size} open merge request(s) for synchronization")
      mrs.each { |mr_instance| process_mr(mr_instance) }
      log(:info, "Merge request synchronization completed#{" for job ##{job_id}" if job_id}")
    end

    private

    # Project id
    #
    # @return [Number]
    def project_id
      @project_id ||= @project.id
    end

    # Process merge request
    #
    # @param [MergeRequest] mr_instance
    # @return [void]
    def process_mr(mr_instance)
      gitlab_mr = fetch_mr(project_id, mr_instance.iid)
      iid = mr_instance.iid

      return if gitlab_mr.is_a?(StandardError)
      return destroy_mr(mr_instance) if gitlab_mr.blank?
      return close_mr(mr_instance, gitlab_mr.state) if gitlab_mr.state != "opened"
      return add_job_association!(mr_instance) if orphaned_mr?(mr_instance)
      return close_orphaned_mr(mr_instance) if mr_instance.job.nil?

      log(:info, "  merge request '!#{iid}' is in sync")
    rescue StandardError => e
      log(:error, " failed to process merge request '!#{iid}' - #{e.message}")
    end

    # Fetch gitlab merge request
    #
    # @param [Integer] project_id
    # @param [Integer] mr_iid
    # @return [Gitlab::ObjectifiedHash]
    def fetch_mr(project_id, mr_iid)
      gitlab.merge_request(project_id, mr_iid)
    rescue Gitlab::Error::NotFound
      nil
    rescue StandardError => e
      log(:error, " failed to fetch merge request '!#{mr_iid}' - #{e.message}")
      e
    end

    # Update job covering merge request based on ecosystem and changed directories
    #
    # @param [Update::Job] mr_instance
    def update_job_covering_mr(mr_instance)
      @project.update_job_covering(
        package_ecosystem: mr_instance.package_ecosystem,
        changed_directories: mr_instance.changed_directories,
        name: mr_instance.config_name
      )
    end

    # Is merge request orphaned but still has a job that covers it
    #
    # @param [MergeRequest] mr_instance
    # @return [Boolean]
    def orphaned_mr?(mr_instance)
      return false if mr_instance.job

      update_job_covering_mr(mr_instance).present?
    end

    # Destroy local mr record
    #
    # @param [MergeRequest] mr_instance
    # @return [void]
    def destroy_mr(mr_instance)
      log(:warn, "  merge request '!#{mr_instance.iid}' not found, removing local record!")
      mr_instance.destroy!
    end

    # Update job association for merge request
    #
    # @param [MergeRequest] mr_instance
    # @return [void]
    def add_job_association!(mr_instance)
      log(:info, "  adding job association for merge request '!#{mr_instance.iid}'")
      job = update_job_covering_mr(mr_instance)

      mr_instance.update!(job: job)
    end

    # Close local merge request record
    #
    # @param [MergeRequest] mr_instance
    # @param [String] state
    # @return [void]
    def close_mr(mr_instance, state)
      log(:warn, "  merge request '!#{mr_instance.iid}' found in #{state} state, closing local record!")
      mr_instance.update!(state: "closed")
    end

    # Close orphaned merge request
    #
    # @param [MergeRequest] mr_instance
    # @return [void]
    def close_orphaned_mr(mr_instance)
      iid = mr_instance.iid
      log(:warn, "  merge request '!#{iid}' is orphaned (no corresponding update job), closing it!")

      mr_instance.update!(state: "closed")
      Gitlab::BranchRemover.call(@project.id, mr_instance.branch)
      Gitlab::MergeRequest::Commenter.call(project_id, iid, <<~MSG)
        This merge request has been closed by dependabot-gitlab because it is no longer associated with an active update job configuration that produced it initially.
        dependabot-gitlab will re-create this update if the following dependency is covered by another active update job configuration.
      MSG
    end

    # Project tagged log message
    #
    # @param [Symbol] level
    # @param [String] message
    # @return [void]
    def log(level, message)
      super(level, message, tags: [@project.id])
    end
  end
end
