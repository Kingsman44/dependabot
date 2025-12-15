# frozen_string_literal: true

class Session < ApplicationRecord
  belongs_to :user

  before_create :generate_remember_token

  def regenerate_remember_token
    update!(remember_token: new_remember_token)
  end

  private

  def generate_remember_token
    self.remember_token = new_remember_token
  end

  def new_remember_token
    SecureRandom.base58(24)
  end
end
