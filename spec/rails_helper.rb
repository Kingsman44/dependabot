# frozen_string_literal: true

ENV["RAILS_ENV"] ||= "test"
ENV["MOCK_URL"] ||= "https://localhost"
ENV["SETTINGS__LOG_STDOUT"] = "false"
ENV["SETTINGS__LOG_COLOR"] = "false"
ENV["SETTINGS__LOG_LEVEL"] = "debug"
ENV["SETTINGS__PROJECT_REGISTRATION"] = "system_hook"

require_relative "support/simplecov_helper"
require_relative "support/dependabot_helper"
require_relative "support/rake_helper"
require_relative "support/test_containers"

TestContainers.start!

require_relative "../config/environment"
require_relative "support/system/system_helper"
require_relative "support/active_job_helpers"

require "rspec/rails"

abort("The Rails environment is running in production mode!") if Rails.env.production?

begin
  AppConfig.standalone? ? Sqlite::Database.reset! : ActiveRecord::Migration.maintain_test_schema!
rescue ActiveRecord::PendingMigrationError => e
  abort e.to_s.strip
end

AllureRspec.configure do |config|
  config.results_directory = "tmp/allure-results"
  config.clean_results_directory = true
end

ci = ENV["CI"] == "true"

RSpec.configure do |config|
  config.formatter = AllureRspecFormatter if ci

  config.include Anyway::Testing::Helpers
  config.include FactoryBot::Syntax::Methods
  config.include ActiveSupport::Testing::TimeHelpers
  config.use_active_record = true
  config.use_transactional_fixtures = false
  config.filter_rails_from_backtrace!

  config.expect_with :rspec do |expectations|
    expectations.include_chain_clauses_in_custom_matcher_descriptions = true
  end

  config.mock_with :rspec do |mocks|
    mocks.verify_partial_doubles = true
  end

  config.shared_context_metadata_behavior = :apply_to_host_groups
  config.filter_run_when_matching :focus
  config.order = :random
  config.threadsafe = false
  config.example_status_persistence_file_path = "tmp/rspec_examples.txt"

  config.around do |example|
    env = {
      "SETTINGS__GITLAB_ACCESS_TOKEN" => "test_token",
      "SETTINGS__GITLAB_URL" => ENV["MOCK_URL"],
      "SETTINGS__DEPENDABOT_URL" => ENV["SETTINGS__DEPENDABOT_URL"] || "https://dependabot-gitlab.com",
      "DEPENDABOT_NATIVE_HELPERS_PATH" => ENV["DEPENDABOT_NATIVE_HELPERS_PATH"] || Rails.root.join("helpers").to_s,
      "SETTINGS__ANONYMOUS_ACCESS" => example.metadata[:with_auth] ? "false" : "true"
    }

    [AppConfig, UpdaterConfig, CredentialsConfig].each { |conf| conf.instance_variable_set(:@instance, nil) }

    ENV["DEPENDABOT_JOB_PATH"] = nil

    standalone_mode = (ENV["SETTINGS__STANDALONE"] == "true")
    standalone_spec = example.metadata[:standalone]

    Current.reset

    if ci
      label = if example.metadata[:standalone]
                "unit (standalone)"
              elsif example.metadata[:system]
                "system"
              else
                "unit (service)"
              end
      Allure.label("testType", label)
      # hide skipped tests from report
      Allure.label("hidden", "true") if (!standalone_mode && standalone_spec) || (standalone_mode && !standalone_spec)
    end

    with_env(env) do
      if (!standalone_mode && standalone_spec) || (standalone_mode && !standalone_spec)
        example.skip
      else
        example.run
      end
    end
  end

  config.after(:suite) do
    TestContainers.stop!
  end
end
