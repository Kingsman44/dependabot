# frozen_string_literal: true

class SessionUserIndex < Mongoid::Migration
  def self.up
    begin
      User.collection.update_many({}, { "$unset" => { remember_token: 1 } })
      User.collection.indexes.drop_one("remember_token_1")
    rescue StandardError => e
      ApplicationHelper.log(:error, "Error dropping index or remember token: #{e.message}")
    end

    Session.create_indexes
    User.create_indexes
  end

  def self.down; end
end
