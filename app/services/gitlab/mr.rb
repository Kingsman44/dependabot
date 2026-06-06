# frozen_string_literal: true

module Gitlab
  module Mr
    class ApiError < StandardError; end
    class DependencyFileNotSupported < StandardError; end
  end
end
