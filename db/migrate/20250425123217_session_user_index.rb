# frozen_string_literal: true

class SessionUserIndex < Mongoid::Migration
  def self.up
    begin
      User.collection.indexes.drop_one("remember_token_1")
    rescue StandardError => e
      ApplicationHelper.log(:error, "Error dropping index: #{e.message}")
    end

    Session.create_indexes
    User.create_indexes
  end

  def self.down; end
end
