# frozen_string_literal: true

describe "GoodJob initializer" do # rubocop:disable RSpec/DescribeClass
  subject(:invalid_cron_jobs) do
    Rails.application.config.good_job.cron.filter_map do |name, options|
      class_name = options.fetch(:class)
      job_class = class_name.safe_constantize

      "#{name}: #{class_name}" unless job_class&.<=(ApplicationJob)
    end
  end

  it "references existing application jobs" do
    expect(invalid_cron_jobs).to be_empty
  end
end
