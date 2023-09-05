# frozen_string_literal: true

module AuthHelper
  class AuthError < StandardError; end

  # Authenticate user using basic authorization
  #
  # @param [String] authorization
  # @return [User]
  # @raise [AuthError]
  def authenticate!(authorization)
    username, password = authorization
                         .split(" ").last
                         .then { |encoded| Base64.decode64(encoded).split(":") }

    user = User.find_by(username: username)
    raise AuthError, "Unauthorized" unless user.authenticate(password)

    user
  rescue Mongoid::Errors::DocumentNotFound
    raise AuthError, "Unauthorized"
  end
  module_function :authenticate!
end
