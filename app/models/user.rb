# frozen_string_literal: true

require "active_record/secure_password"

class User
  include Mongoid::Document
  include Mongoid::Timestamps
  include ActiveModel::SecurePassword

  extend ActiveRecord::SecurePassword::ClassMethods

  field :username, type: String
  field :password_digest, type: String

  has_secure_password
  has_many :sessions, dependent: :destroy

  index({ username: 1 }, { unique: true })

  validates! :username, presence: true, uniqueness: { message: "'%<value>s' has already been taken" }

  # Check if class has the attribute
  # This method is used by rails authenticate_by method coming from SecurePassword::ClassMethods
  #
  # @param [<String, Symbol>] attribute_name
  # @return [Boolean]
  def self.has_attribute?(attribute_name) # rubocop:disable Naming/PredicateName
    fields.key?(attribute_name.to_s)
  end

  class Entity < Grape::Entity
    expose :username, documentation: { type: String, desc: "Username of registered user" }

    # Example response
    #
    # @return [Hash]
    def self.example_response
      { username: "user" }
    end
  end
end
