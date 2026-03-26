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
      when "/metrics/"
        auth_metrics?(request)
      else
        auth?(request)
      end
    end

    private

    # Authenticate metrics route
    #
    # @param [ActionDispatch::Request] request
    # @return [Boolean]
    def auth_metrics?(request)
      return false unless AppConfig.metrics?

      auth?(request)
    end

    # Authenticate request
    #
    # @param [ActionDispatch::Request] request
    # @return [Boolean]
    def auth?(request)
      resolve_user(request).present?
    end
  end
end
