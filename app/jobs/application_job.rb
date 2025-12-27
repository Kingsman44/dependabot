# frozen_string_literal: true

class ApplicationJob < ActiveJob::Base
  include GoodJob::ActiveJobExtensions::Labels
  include GoodJob::ActiveJobExtensions::Concurrency
  include ApplicationHelper
end
