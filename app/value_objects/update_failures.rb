# frozen_string_literal: true

# Thread local global error store
#
class UpdateFailures
  class << self
    # Failure object
    #
    # @param [Error] error
    # @return [Hash]
    def failure(error)
      {
        klass: error.class,
        message: error.message,
        backtrace: error.backtrace
      }
    end

    # Capture update job error
    #
    # @param [Error] error
    # @return [void]
    def add(error)
      fetch.push(failure(error))
    end

    # General update failures
    #
    # @return [Array]
    def update_failures
      fetch.reject { |error| update_impossible?(error) }
    end

    # Failures with update impossible errors
    #
    # @return [Array]
    def update_impossible_failures
      fetch.select { |error| update_impossible?(error) }
    end

    private

    # Update impossible failure check
    #
    # @param [Hash] error
    # @return [Boolean]
    def update_impossible?(error)
      error[:klass].to_s == %w[Dependabot Update Checker UpdateImpossible].join("::")
    end

    # Current failures
    #
    # @return [Array]
    def fetch
      RequestStore.fetch(:errors) { [] }
    end
  end
end
