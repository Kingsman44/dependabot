# frozen_string_literal: true

class AuthConstraint
  class << self
    include SessionHelper

    # Constraint matches predicate
    #
    # @param [ActionDispatch::Request] request
    # @return [Boolean]
    def matches?(request)
      return true if AppConfig.anonymous_access

      case request.path
      when "/sidekiq/"
        auth_sidekiq(request)
      when "/metrics/"
        auth_metrics(request)
      else
        auth(request)
      end
    end

    private

    # Authenticate metrics route
    #
    # @param [ActionDispatch::Request] request
    # @return [Boolean]
    def auth_metrics(request)
      return false unless AppConfig.metrics?

      auth(request)
    end

    # Authenticate Sidekiq route
    #
    # @param [ActionDispatch::Request] request
    # @return [Boolean]
    def auth_sidekiq(request)
      session = current_session(request)
      return false unless session

      session.user.admin?
    end

    # Authenticate request
    #
    # @param [ActionDispatch::Request] request
    # @return [Boolean]
    def auth(request)
      current_session(request).present? || basic_auth?(request)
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

    # Authenticate request using basic authorization
    #
    # @param [ActionDispatch::Request] request
    # @return [Boolean]
    def basic_auth?(request)
      authorization = request.get_header("HTTP_AUTHORIZATION")
      authorization && AuthHelper.authenticate_basic_auth(authorization).present?
    rescue AuthHelper::AuthError
      false
    end
  end
end
