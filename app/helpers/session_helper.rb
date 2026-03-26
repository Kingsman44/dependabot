# frozen_string_literal: true

module SessionHelper
  # Find session by cookie
  #
  # @return [Session]
  def find_session_by_cookie(session_id)
    Session.find(session_id) if session_id.present?
  rescue ActiveRecord::RecordNotFound
    nil
  end

  # Find session by remember token
  #
  # @param [String] token
  # @return [Session]
  def find_session_by_remember_token(token)
    Session.find_by(remember_token: token) if token.present?
  rescue ActiveRecord::RecordNotFound
    nil
  end

  # Resolve current session from request cookies
  #
  # @param [ActionDispatch::Request] request
  # @return [Session, nil]
  def current_session(request)
    cookie_jar = request.cookie_jar

    if cookie_jar.signed[:session_id].present?
      find_session_by_cookie(cookie_jar.signed[:session_id])
    elsif cookie_jar.encrypted[:remember_token].present?
      find_session_by_remember_token(cookie_jar.encrypted[:remember_token])
    end
  end

  # Resolve user from basic authorization header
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

  # Resolve user from session or basic auth
  #
  # @param [ActionDispatch::Request] request
  # @return [User, nil]
  def resolve_user(request)
    current_session(request)&.user || basic_auth_user(request)
  end
end
