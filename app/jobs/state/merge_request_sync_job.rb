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
      @project = find_project(id: project_id)

      run_within_context({ job: "mr_sync", project: @project.name, job_id: job_id }) do
        log(:info, "Triggering merge request synchronization#{" for job ##{job_id}" if job_id}...")

        job = @project.update_jobs.find_by(id: job_id) if job_id
        mr_search_params = { state: "opened",
                             package_ecosystem: job&.package_ecosystem,
                             directory: job&.directory }.compact

        mrs = @project.merge_requests.where(mr_search_params)
        return log(:info, "No open merge requests found for synchronization") if mrs.empty?

        log(:info, "Found #{mrs.size} open merge request(s) for synchronization")
        mrs.each { |mr_instance| process_mr(@project.id, mr_instance) }
        log(:info, "Merge request synchronization completed#{" for job ##{job_id}" if job_id}")
      end
    end

    private

    def process_mr(project_id, mr_instance)
      gitlab_mr = fetch_mr(project_id, mr_instance.iid)

      return if gitlab_mr.is_a?(StandardError)
      return destroy_mr(mr_instance) if gitlab_mr.blank?
      return close_mr(mr_instance) if gitlab_mr.state == "closed"
      return close_orphaned_mr(mr_instance, gitlab_mr) if orphaned_mr?(mr_instance)

      log(:info, "  merge request '!#{mr_instance.iid}' is in sync")
    end

    def fetch_mr(project_id, mr_iid)
      gitlab.merge_request(project_id, mr_iid)
    rescue Gitlab::Error::NotFound
      nil
    rescue StandardError => e
      log(:error, " failed to fetch merge request '!#{mr_iid}' - #{e.message}")
      e
    end

    def orphaned_mr?(mr_instance)
      job = @project.update_jobs.exists?(package_ecosystem: mr_instance.package_ecosystem,
                                         directory: mr_instance.directory)
      job ? false : true
    end

    def destroy_mr(mr_instance)
      log(:warn, "  merge request '!#{mr_instance.iid}' not found, removing local record!")
      mr_instance.destroy!
    end

    def close_mr(mr_instance)
      log(:warn, "  merge request '!#{mr_instance.iid}' found in closed state, closing local record!")
      mr_instance.update!(state: "closed")
    end

    def close_orphaned_mr(mr_instance, gitlab_mr)
      log(:warn, "  merge request '!#{mr_instance.iid}' is orphaned (no corresponding update job), closing it!")
      mr_instance.update!(state: "closed")
      Gitlab::BranchRemover.call(@project.id, gitlab_mr.source_branch)
      Gitlab::MergeRequest::Commenter.call(
        @project.id,
        gitlab_mr.iid,
        <<~MSG
          This merge request has been closed by dependabot-gitlab because it is no longer associated with an active update job configuration that produced it initially.
          dependabot-gitlab will re-create this update if the following dependency is covered by another active update job configuration.
        MSG
      )
    end
  end
end
