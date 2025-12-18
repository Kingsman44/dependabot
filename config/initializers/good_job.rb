# frozen_string_literal: true

return if AppConfig.standalone?

Rails.application.configure do
  config.good_job.max_threads = ENV.fetch("RAILS_MAX_THREADS", 5).to_i
  config.good_job.enable_cron = true

  config.good_job.cron = {
    project_registration: {
      cron: AppConfig.project_registration_cron,
      class: "ProjectRegistrationJob",
      description: "Automatically scan for projects and register them if configuration file is present",
      enabled_by_default: -> { AppConfig.project_registration == "automatic" }
    },
    security_vulnerability_update: {
      cron: "every 12 hours",
      class: "SecurityVulnerabilityUpdateJob",
      description: "Update local copy of GitHub security vulnerability database",
      enabled_by_default: -> { CredentialsConfig.github_access_token.present? }
    }
  }
end
