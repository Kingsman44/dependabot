# frozen_string_literal: true

# rubocop:disable Rails/I18nLocaleTexts
class SessionsController < ApplicationController
  allow_unauthenticated_access only: %i[new create]

  rate_limit to: AppConfig.ui_login_rate_limit, within: 1.minute, only: :create, with: lambda {
    flash[:warning] = "Try again later."
    redirect_to(sign_in_url)
  }

  def new
    redirect_to projects_path if AppConfig.anonymous_access || authenticated?
  end

  def create
    if (user = authenticate_user)
      session = start_new_session_for(user)
      remember(session) if params[:remember_me] == "1"
      redirect_to after_authentication_url
    else
      flash[:danger] = "Invalid username or password!"
      redirect_to(sign_in_path)
    end
  end

  def destroy
    forget
    terminate_session
    redirect_to sign_in_path
  end

  private

  def authenticate_user
    User.authenticate_by(params.permit(:username, :password))
  rescue ActiveRecord::RecordNotFound
    nil
  end
end
# rubocop:enable Rails/I18nLocaleTexts
