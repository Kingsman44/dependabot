# frozen_string_literal: true

class MergeRequest < ApplicationRecord
  belongs_to :project

  has_and_belongs_to_many :vulnerabilities, join_table: :merge_requests_vulnerabilities

  before_save :update_metadata

  def vulnerability_ids
    vulnerabilities.pluck(:id)
  end

  def source_branch
    branch
  end

  # Set merge request status to closed
  #
  # @return [void]
  def close
    update!(state: "closed")
  end

  private

  def update_metadata
    self.vulnerability_severities = vulnerabilities.distinct.pluck(:severity)
  end
end
