# frozen_string_literal: true

module Container
  class Failure < StandardError; end
  class TimeoutFailure < Failure; end
end
