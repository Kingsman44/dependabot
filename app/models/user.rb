# frozen_string_literal: true

require "active_record/secure_password"

class User
  include Mongoid::Document
  include Mongoid::Timestamps
  include ActiveModel::SecurePassword

  extend ActiveRecord::SecurePassword::ClassMethods

  ROLES = %w[admin viewer].freeze

  field :username, type: String
  field :password_digest, type: String
  field :role, type: String

  has_secure_password
  has_many :sessions, dependent: :destroy

  index({ username: 1 }, { unique: true })

  before_validation :set_default_role, if: -> { role.blank? }

  validates! :username, presence: true, uniqueness: { message: "'%<value>s' has already been taken" }
  validates! :role, inclusion: { in: ROLES, message: "'%<value>s' is not a valid role" }

  # Check if class has the attribute
  # This method is used by rails authenticate_by method coming from SecurePassword::ClassMethods
  #
  # @param [<String, Symbol>] attribute_name
  # @return [Boolean]
  def self.has_attribute?(attribute_name) # rubocop:disable Naming/PredicatePrefix -- called by rails internals
    fields.key?(attribute_name.to_s)
  end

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
