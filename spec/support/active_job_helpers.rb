# frozen_string_literal: true

RSpec.configure do |config|
  config.include ActiveJob::TestHelper, type: :job

  config.before(:suite) do
    ActiveJob::Base.queue_adapter = :test
  end

  config.before(:each, type: :job) do
    clear_enqueued_jobs
    clear_performed_jobs
  end
end
