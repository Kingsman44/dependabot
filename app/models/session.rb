# frozen_string_literal: true

# User session
#
# @!attribute id
#   @return [Integer]
# @!attribute created_at
#   @return [DateTime]
# @!attribute updated_at
#   @return [DateTime]
# @!attribute ip_address
#   @return [String]
# @!attribute remember_token
#   @return [String]
# @!attribute user_agent
#   @return [String]
# @!attribute user_id
#   @return [Integer]
# @!attribute user
#   @return [User]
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
