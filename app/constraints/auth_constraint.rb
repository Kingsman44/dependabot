# frozen_string_literal: true

class AuthConstraint
  class << self
    include SessionHelper

    def matches?(request)
      return true if AppConfig.anonymous_access
      return false if request.path == "/metrics/" && !AppConfig.metrics?

      session_auth?(request) || basic_auth?(request)
    end

    private

    # Authenticate user using session
    #
    # @param [<Type>] request
    # @return [Boolean]
    def session_auth?(request)
      cookie_jar = request.cookie_jar
      session = if cookie_jar.signed[:session_id].present?
                  find_session_by_cookie(cookie_jar.signed[:session_id])
                elsif cookie_jar.encrypted[:remember_token].present?
                  find_session_by_remember_token(cookie_jar.encrypted[:remember_token])
                end

      session.present?
    end

    def basic_auth?(request)
      authorization = request.get_header("HTTP_AUTHORIZATION")
      authorization && AuthHelper.authenticate_basic_auth(authorization).present?
    rescue AuthHelper::AuthError
      false
    end
  end
end
