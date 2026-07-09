# frozen_string_literal: true

class ApplicationJob < ActiveJob::Base
  include GoodJob::ActiveJobExtensions::Labels
  include GoodJob::ActiveJobExtensions::Concurrency
  include ApplicationHelper

  before_perform do |_job|
    Current.job_labels = Array(self.class.good_job_labels).dup
  end
end
