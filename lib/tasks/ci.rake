# frozen_string_literal: true

# rubocop:disable Rails/RakeEnvironment, Metrics/BlockLength
namespace :ci do
  desc "Merge coverage report from multiple files"
  task :merge_coverage do
    require "simplecov"

    SimpleCov.collate Dir["reports/coverage/*/.resultset.json"]
  end

  desc "Update current merge request with Allure E2E test report URL (GitLab CI auto-detection)"
  task :add_allure_report_link do
    # Auto-detect GitLab CI environment variables
    project_id = ENV["CI_PROJECT_ID"]
    mr_iid = ENV["CI_MERGE_REQUEST_IID"]

    next unless mr_iid

    unless project_id && mr_iid
      puts "❌ Missing required GitLab CI environment variables"
      puts "This task requires CI_PROJECT_ID and CI_MERGE_REQUEST_IID environment variables"
      puts ""
      puts "Usage in GitLab CI:"
      puts "  script: bundle exec rake ci:add_allure_report_link"
      exit 1
    end

    require_relative "../task_helpers/allure_report_updater"

    begin
      AllureReportUpdater.new(project_id.to_i, mr_iid.to_i).call
    rescue StandardError => e
      puts "❌ Failed to update merge request: #{e.message}"
      exit 1
    end
  end
end
# rubocop:enable Rails/RakeEnvironment, Metrics/BlockLength
