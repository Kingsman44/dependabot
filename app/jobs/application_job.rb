# frozen_string_literal: true

class ApplicationJob < ActiveJob::Base
  include GoodJob::ActiveJobExtensions::Labels
  include GoodJob::ActiveJobExtensions::Concurrency
  include ApplicationHelper

  after_perform do |_job|
    # Clear RequestStore to avoid leaking data between jobs
    RequestStore.clear!
  end
end
