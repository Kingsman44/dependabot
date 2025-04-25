# frozen_string_literal: true

module Authentication
  extend ActiveSupport::Concern

  included do
    before_action :require_authentication
    helper_method :authenticated?
  end

  class_methods do
    def allow_unauthenticated_access(**options)
      skip_before_action :require_authentication, **options
    end
  end

  private

  # Forget user
  #
  # @return [void]
  def forget
    cookies.delete :remember_token
  end

  # Remember user
  #
  # @param [Session] session
  # @return [void]
  def remember(session)
    session.regenerate_remember_token
    cookies.permanent.encrypted[:remember_token] = session.remember_token
  end

  # User is authenticated
  #
  # @return [Session]
  def authenticated?
    resume_session
  end

  # Require authentication
  #
  # @return [void]
  def require_authentication
    AppConfig.anonymous_access || resume_session || request_authentication
  end

  # Resume session
  #
  # @return [Session]
  def resume_session
    Current.session ||= if cookies.signed[:session_id]
                          find_session_by_cookie(cookies.signed[:session_id])
                        elsif cookies.permanent.encrypted[:remember_token].present?
                          find_session_by_remember_token(cookies.permanent.encrypted[:remember_token])
                        end
  end

  # Find session by cookie
  #
  # @return [Session]
  def find_session_by_cookie(_id)
    Session.find_by(id: cookies.signed[:session_id]) if cookies.signed[:session_id]
  rescue Mongoid::Errors::DocumentNotFound
    nil
  end

  # Find session by remember token
  #
  # @param [String] token
  # @return [Session]
  def find_session_by_remember_token(token)
    Session.find_by(remember_token: token) if token.present?
  rescue Mongoid::Errors::DocumentNotFound
    nil
  end

  # Request authentication by redirecting to sign-in page
  #
  # @return [void]
  def request_authentication
    session[:return_to_after_authenticating] = request.url
    redirect_to sign_in_path
  end

  # Url from which the user was redirected to sign in
  #
  # @return [String]
  def after_authentication_url
    session.delete(:return_to_after_authenticating) || root_url
  end

  # Start a new session for the user
  #
  # @param [User] user
  # @return [Session]
  def start_new_session_for(user)
    user.sessions.create!(user_agent: request.user_agent, ip_address: request.remote_ip).tap do |session|
      Current.session = session
      remember(session) if remember_me
      cookies.signed[:session_id] = {
        value: session.id,
        expires: 1.week.from_now,
        httponly: true,
        same_site: :lax
      }
    end
  end

  # Destroy session
  #
  # @return [void]
  def terminate_session
    Current.session.destroy
    cookies.delete(:session_id)
  end
end
