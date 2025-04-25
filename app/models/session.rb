# frozen_string_literal: true

require "active_record/secure_token"

class Session
  include Mongoid::Document
  include Mongoid::Timestamps
  include ActiveRecord::SecureToken

  field :user_agent, type: String
  field :ip_address, type: String
  field :remember_token, type: String

  belongs_to :user

  has_secure_token :remember_token, on: :create

  validates! :remember_token, presence: true, uniqueness: { message: "'%<value>s' has already been taken" }

  index({ user_id: 1 })
  index({ remember_token: 1 }, { unique: true })
end
