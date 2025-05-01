# frozen_string_literal: true

module SessionHelper
  # Find session by cookie
  #
  # @return [Session]
  def find_session_by_cookie(session_id)
    Session.find_by(id: session_id) if session_id.present?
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
end
