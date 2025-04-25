# frozen_string_literal: true

class Session
  include Mongoid::Document
  include Mongoid::Timestamps

  field :user_agent, type: String
  field :ip_address, type: String
  field :remember_token, type: String

  belongs_to :user

  index({ user_id: 1 })
  index({ remember_token: 1 }, { unique: true })

  after_create :regenerate_remember_token

  def regenerate_remember_token
    SecureRandom.base58(24).tap do |token|
      update_attributes!(remember_token: token)
    end
  end
end
