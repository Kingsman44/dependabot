# frozen_string_literal: true

# :reek:MissingSafeMethod

class ApplicationController < ActionController::Base
  include ApplicationHelper
  include Authentication

  protect_from_forgery with: :exception

  private

  # Check if user is allowed to access resource
  #
  # @return [void] <description>
  def check_access!
    return if AppConfig.anonymous_access
    return if Current.session&.user&.admin?

    head :forbidden
  end

  # Add success notification
  #
  # @param [String] message
  # @return [void]
  def notify_success(message)
    flash[:success] = message

    yield
  end

  # Add warning notification
  #
  # @param [String] message
  # @return [void]
  def notify_warning(message)
    flash[:warning] = message

    yield
  end

  # Handle error
  #
  # @param [StandardError] error
  # @return [void]
  def notify_error(error, error_prefix: "Oops, something went wrong: ")
    flash[:danger] = "#{error_prefix}#{error}"

    yield
  end
end
