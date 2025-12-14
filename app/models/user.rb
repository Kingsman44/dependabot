# frozen_string_literal: true

class User < ApplicationRecord
  ROLES = %w[admin viewer].freeze

  has_secure_password
  has_many :sessions, dependent: :destroy

  before_validation :set_default_role, if: -> { role.blank? }

  validates! :username, presence: true, uniqueness: { message: "'%<value>s' has already been taken" }
  validates! :role, inclusion: { in: ROLES, message: "'%<value>s' is not a valid role" }

  # User with admin role
  #
  # @return [Boolean]
  def admin?
    role == "admin"
  end

  private

  # Set default role
  #
  # @return [void]
  def set_default_role
    self.role = "viewer"
  end

  class Entity < Grape::Entity
    expose :username, documentation: { type: String, desc: "Username of registered user" }
    expose :role, documentation: { type: String, desc: "Role of registered user: #{ROLES}" }

    # Example response
    #
    # @return [Hash]
    def self.example_response
      { username: "user", role: "viewer" }
    end
  end
end
