# frozen_string_literal: true

module Gitlab
  module MergeRequest
    class ApiError < StandardError; end
    class DependencyFileNotSupported < StandardError; end
  end
end
