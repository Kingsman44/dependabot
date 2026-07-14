# frozen_string_literal: true

module MrJobConcern
  extend ActiveSupport::Concern

  included do
    delegate :package_ecosystem, :changed_directories, :config_name, :web_url, to: :mr

    attr_reader :project_name, :mr_iid
  end

  private

  # Initialize gitlab client with project specific token
  #
  # @return [void]
  def init_gitlab
    token = project.gitlab_access_token
    return unless token

    log(:debug, "Initializing gitlab client with project specific token")
    Gitlab::ClientWithRetry.client_access_token = token
  end

  # Persisted project
  #
  # @return [Project]
  def project
    return @project if defined?(@project)

    @project = Project.find_by(name: project_name)
  end

  # Find merge request
  #
  # @return [MergeRequest]
  def mr
    return @mr if defined?(@mr)

    @mr = project.merge_requests.find_by(iid: mr_iid)
  end

  # Upstream targeted refresh arguments
  #
  # @return [Hash]
  def refresh_args
    args = {
      name: Update::Run::MERGE_REQUEST_UPDATE,
      dependency_names: mr.dependency_names,
      target_merge_request_id: mr.id,
      security_updates_only: mr.security_update,
      ignore_rules: true
    }
    return args if mr.dependency_group_name.blank?

    args.merge(
      name: Update::Run::GROUPED_MERGE_REQUEST_UPDATE,
      dependency_group_to_refresh: mr.dependency_group_name
    )
  end
end
