# frozen_string_literal: true

class IssueMrIndex < Mongoid::Migration
  def self.up
    VulnerabilityIssue.create_indexes
    MergeRequest.create_indexes
  end

  def self.down; end
end
