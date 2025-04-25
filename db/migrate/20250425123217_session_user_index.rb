# frozen_string_literal: true

class SessionUserIndex < Mongoid::Migration
  def self.up
    Session.create_indexes
    User.create_indexes
  end

  def self.down; end
end
