# frozen_string_literal: true

class RunTimestampIndex < Mongoid::Migration
  def self.up
    Update::Run.create_indexes
  end

  def self.down; end
end
