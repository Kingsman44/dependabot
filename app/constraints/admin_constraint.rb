# frozen_string_literal: true

class AdminConstraint
  class << self
    include SessionHelper

    # Constraint matches predicate - requires admin role
    #
    # @param [ActionDispatch::Request] request
    # @return [Boolean]
    def matches?(request)
      return true if AppConfig.anonymous_access

      admin?(request)
    end

    private

    # Check if request is from an admin user
    #
    # @param [ActionDispatch::Request] request
    # @return [Boolean]
    def admin?(request)
      user = resolve_user(request)
      user&.admin? || false
    end

    # Resolve user from session cookie or basic auth
    #
    # @param [ActionDispatch::Request] request
    # @return [User, nil]
    def resolve_user(request)
      current_session(request)&.user || basic_auth_user(request)
    end

    # Current session
    #
    # @param [ActionDispatch::Request] request
    # @return [Session]
    def current_session(request)
      cookie_jar = request.cookie_jar

      if cookie_jar.signed[:session_id].present?
        find_session_by_cookie(cookie_jar.signed[:session_id])
      elsif cookie_jar.encrypted[:remember_token].present?
        find_session_by_remember_token(cookie_jar.encrypted[:remember_token])
      end
    end

    # Authenticate request using basic authorization and return user
    #
    # @param [ActionDispatch::Request] request
    # @return [User, nil]
    def basic_auth_user(request)
      authorization = request.get_header("HTTP_AUTHORIZATION")
      return unless authorization

      AuthHelper.authenticate_basic_auth(authorization)
    rescue AuthHelper::AuthError
      nil
    end
  end
end
