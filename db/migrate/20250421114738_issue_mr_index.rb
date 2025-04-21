# frozen_string_literal: true

class IssueMrIndex < Mongoid::Migration
  def self.up
    VulnerabilityIssue.where(severity: nil).each do |issue|
      issue.severity = issue.vulnerability.severity
      issue.save!
    rescue StandardError => e
      ApplicationHelper.log(:warn, "Failed to set severity for issue #{issue.iid}: #{e.message}")
    end

    VulnerabilityIssue.create_indexes
    MergeRequest.create_indexes
  end

  def self.down; end
end
