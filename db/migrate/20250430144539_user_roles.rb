# frozen_string_literal: true

class UserRoles < Mongoid::Migration
  def self.up
    User.each do |user|
      # Check if the user has a role
      next if user.role.present?

      user.update_attributes!(role: "admin")
    end
  end

  def self.down; end
end
