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

      resolve_user(request)&.admin? || false
    end
  end
end
