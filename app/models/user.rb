# frozen_string_literal: true

# User account
#
# @!attribute id
#   @return [Integer]
# @!attribute created_at
#   @return [DateTime]
# @!attribute updated_at
#   @return [DateTime]
# @!attribute password_digest
#   @return [String]
# @!attribute role
#   @return [String]
# @!attribute username
#   @return [String]
# @!attribute sessions
#   @return [Array<Session>]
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
end
