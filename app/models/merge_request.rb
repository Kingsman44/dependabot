# frozen_string_literal: true

# Merge request for dependency updates
#
# @!attribute id
#   @return [Integer]
# @!attribute auto_merge
#   @return [Boolean]
# @!attribute branch
#   @return [String]
# @!attribute commit_message
#   @return [String]
# @!attribute created_at
#   @return [DateTime]
# @!attribute updated_at
#   @return [DateTime]
# @!attribute dependency_changes
#   @return [Array<Hash>]
# @!attribute changed_directories
#   @return [Array<String>]
# @!attribute dependency_group_name
#   @return [String]
# @!attribute config_name
#   @return [String]
# @!attribute iid
#   @return [Integer]
# @!attribute main_dependency
#   @return [String]
# @!attribute package_ecosystem
#   @return [String]
# @!attribute project_id
#   @return [Integer]
# @!attribute squash
#   @return [Boolean]
# @!attribute security_update
#   @return [Boolean]
# @!attribute state
#   @return [String]
# @!attribute target_branch
#   @return [String]
# @!attribute target_project_id
#   @return [String]
# @!attribute update_from
#   @return [String]
# @!attribute update_job_id
#   @return [Integer]
# @!attribute update_to
#   @return [String]
# @!attribute vulnerability_severities
#   @return [Array<String>]
# @!attribute web_url
#   @return [String]
# @!attribute project
#   @return [Project]
# @!attribute vulnerabilities
#   @return [Array<Vulnerability>]
# @!attribute update_runs
#   @return [Array<Update::Run>]
# @!attribute job
#   @return [Update::Job]
class MergeRequest < ApplicationRecord
  array_attribute :changed_directories, :string, default: []
  array_attribute :vulnerability_severities, :string, default: []

  belongs_to :project
  belongs_to :job, class_name: "Update::Job", foreign_key: :update_job_id, optional: true, inverse_of: :merge_requests

  has_and_belongs_to_many :vulnerabilities, join_table: :merge_requests_vulnerabilities
  has_many :update_run_results,
           class_name: "Update::MergeRequestResult",
           dependent: :delete_all,
           inverse_of: :merge_request
  has_many :update_runs, through: :update_run_results, source: :run

  validates :dependency_group_name,
            uniqueness: { scope: :update_job_id, conditions: -> { where(state: "opened") } },
            if: :opened_grouped_update?

  before_save :update_metadata

  def source_branch
    branch
  end

  # Dependency names captured in the structured dependency changes
  #
  # @return [Array<String>]
  def dependency_names
    dependency_changes.pluck("name")
  end

  # Set merge request status to closed
  #
  # @return [void]
  def close
    update!(state: "closed")
  end

  private

  def opened_grouped_update?
    state == "opened" && dependency_group_name.present? && update_job_id.present?
  end

  def update_metadata
    self.vulnerability_severities = vulnerabilities.distinct.pluck(:severity)
  end
end
