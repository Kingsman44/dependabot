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

      run_within_context({ job: "mr_sync", project: @project.name, job_id: job_id }) do
        log(:info, "Triggering merge request synchronization#{" for job ##{job_id}" if job_id}...")

        job = @project.update_jobs.find_by(id: job_id) if job_id
        mr_search_params = { state: "opened",
                             package_ecosystem: job&.package_ecosystem,
                             directory: job&.directory }.compact

        mrs = @project.merge_requests.where(mr_search_params)
        return log(:info, "No open merge requests found for synchronization") if mrs.empty?

        log(:info, "Found #{mrs.size} open merge request(s) for synchronization")
        mrs.each { |mr_instance| process_mr(mr_instance) }
        log(:info, "Merge request synchronization completed#{" for job ##{job_id}" if job_id}")
      end
    end

    private

    # Project id
    #
    # @return [Number]
    def project_id
      @project_id ||= @project.forked_from_id || @project.id
    end

    # Is project forked
    #
    # @return [Boolean]
    def forked?
      @project.forked_from_id.present?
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
      return close_orphaned_mr(mr_instance) if orphaned_mr?(mr_instance)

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

    # Is merge request orphaned
    #
    # @param [MergeRequest] mr_instance
    # @return [Boolean]
    def orphaned_mr?(mr_instance)
      job = @project.update_jobs.exists?(package_ecosystem: mr_instance.package_ecosystem,
                                         directory: mr_instance.directory)
      job ? false : true
    end

    # Destroy local mr record
    #
    # @param [MergeRequest] mr_instance
    # @return [void]
    def destroy_mr(mr_instance)
      log(:warn, "  merge request '!#{mr_instance.iid}' not found, removing local record!")
      mr_instance.destroy!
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
      close_mr_in_fork(iid) if forked?
      # Even in a forked workflow, branch needs to be deleted within configured project
      Gitlab::BranchRemover.call(@project.id, mr_instance.branch)
      Gitlab::MergeRequest::Commenter.call(project_id, iid, <<~MSG)
        This merge request has been closed by dependabot-gitlab because it is no longer associated with an active update job configuration that produced it initially.
        dependabot-gitlab will re-create this update if the following dependency is covered by another active update job configuration.
      MSG
    end

    # Close merge request in forked project
    #
    # @param [Integer] mr_iid
    # @return [void]
    def close_mr_in_fork(mr_iid)
      gitlab.update_merge_request(@project.forked_from_id, mr_iid, state_event: "close")
    rescue StandardError => e
      log(:warn, " failed to close merge request '!#{mr_iid}' in forked project - #{e.message}")
    end
  end
end
