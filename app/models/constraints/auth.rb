# frozen_string_literal: true

module Constraints
  class Auth
    include AuthHelper

    # Request has logged in user or basic authorization
    #
    # @param [Object] request
    # @return [Boolean]
    def matches?(request)
      return true if AppConfig.anonymous_access

      user_id = request.session[:current_user_id]
      authorization = request.headers["Authorization"]

      return !!User.find_by(id: user_id) if user_id
      return authenticate!(authorization) if authorization

      false
    rescue AuthHelper::AuthError, Mongoid::Errors::DocumentNotFound
      false
    end
  end
end
