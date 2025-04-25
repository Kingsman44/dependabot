# frozen_string_literal: true

class Session
  include Mongoid::Document
  include Mongoid::Timestamps

  field :user_agent, type: String
  field :ip_address, type: String

  belongs_to :user

  index({ user_id: 1 })
end
