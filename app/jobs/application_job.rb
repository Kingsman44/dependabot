# frozen_string_literal: true

class ApplicationJob < ActiveJob::Base
  include GoodJob::ActiveJobExtensions::Labels
  include GoodJob::ActiveJobExtensions::Concurrency
  include ApplicationHelper

  around_perform do |_job, block|
    # Clear RequestStore to ensure no retained data from previous requests is present in the job's execution context
    RequestStore.clear!
    block.call
  ensure
    RequestStore.clear!
  end
end
