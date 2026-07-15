# frozen_string_literal: true

module Gitlab
  module MergeRequest
    class UpdateError < StandardError; end

    class NotFoundError < UpdateError; end
    class MissingChangedDirectoriesError < UpdateError; end
    class CreationFailedError < UpdateError; end
    class LimitReached < UpdateError; end
  end
end
