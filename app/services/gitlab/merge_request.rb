# frozen_string_literal: true

module Gitlab
  module MergeRequest
    class ApiError < StandardError; end
    class DependencyFileNotSupported < StandardError; end
    class LimitReached < StandardError; end
  end
end
