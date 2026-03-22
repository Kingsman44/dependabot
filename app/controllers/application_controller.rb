# frozen_string_literal: true

class ApplicationController < ActionController::Base
  include ApplicationHelper
  include Authentication
  include Pagy::Method

  protect_from_forgery with: :exception

  private

  # Check if user is allowed to access resource
  #
  # @return [void]
  def check_access!
    return if AppConfig.anonymous_access
    return if admin?

    head :forbidden
  end

  def admin?
    Current.session&.user&.admin?
  end
end
