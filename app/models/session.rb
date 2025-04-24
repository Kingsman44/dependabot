# frozen_string_literal: true

class Session
  include Mongoid::Document

  belongs_to :user
end
