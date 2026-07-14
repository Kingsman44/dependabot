# frozen_string_literal: true

# # :reek:DataClump

# Gitlab project
#
# @!attribute id
#   @return [Integer]
# @!attribute created_at
#   @return [DateTime]
# @!attribute updated_at
#   @return [DateTime]
# @!attribute gitlab_access_token
#   @return [String]
# @!attribute last_run_status
#   @return [String]
# @!attribute last_update_run_at
#   @return [DateTime]
# @!attribute name
#   @return [String]
# @!attribute web_url
#   @return [String]
# @!attribute enabled
#   @return [Boolean]
# @!attribute webhook_id
#   @return [Integer]
# @!attribute merge_requests
#   @return [Array<MergeRequest>]
# @!attribute vulnerability_issues
#   @return [Array<VulnerabilityIssue>]
# @!attribute update_jobs
#   @return [Array<Update::Job>]
# @!attribute configuration
#   @return [Configuration]
class Project < ApplicationRecord
  encrypts :gitlab_access_token, deterministic: false

  has_many :merge_requests, dependent: :destroy
  has_many :vulnerability_issues, dependent: :destroy
  has_many :update_jobs, class_name: "Update::Job", dependent: :destroy
  has_one :configuration, dependent: :destroy, autosave: true

  # Find an update job whose configured scope covers changed directories
  #
  # @param [String] package_ecosystem
  # @param [Array<String>] changed_directories
  # @param [String, nil] name
  # @return [Update::Job, nil]
  def update_job_covering(package_ecosystem:, changed_directories:, name: nil)
    jobs = update_jobs.where({ package_ecosystem: package_ecosystem, name: name }.compact)
    jobs.find { |job| Dependabot::DirectoryScope.new(job.directories).covers?(changed_directories) }
  end

  # Open superseded merge requests
  #
  # @param [String] package_ecosystem
  # @param [Array<String>, nil] changed_directories
  # @param [Integer] mr_iid
  # @return [Array<MergeRequest>, ActiveRecord::Relation]
  def superseded_mrs(package_ecosystem:, mr_iid:, changed_directories: nil, **args)
    candidates = merge_requests.where(package_ecosystem: package_ecosystem, state: "opened", **args)
                               .where.not(iid: mr_iid)
    return candidates unless changed_directories

    candidates.select do |merge_request|
      Dependabot::DirectoryScope.new(merge_request.changed_directories).same?(changed_directories)
    end
  end

  # Total open merge requests across all jobs for the overview card
  #
  # @return [Integer]
  def total_open_mrs
    merge_requests.where(state: "opened").count
  end

  # Return projects hash representation
  #
  # @return [Hash]
  def to_hash
    {
      id: id,
      name: name,
      webhook_id: webhook_id,
      web_url: web_url,
      configuration: configuration&.updates
    }
  end
end
