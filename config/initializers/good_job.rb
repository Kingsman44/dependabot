# frozen_string_literal: true

return if AppConfig.standalone?

GoodJob.active_record_parent_class = "ApplicationRecord"

Rails.application.configure do
  config.good_job.enable_cron = true
  config.good_job.poll_interval = 5
  config.good_job.shutdown_timeout = 60
  config.good_job.retry_on_unhandled_error = false
  config.good_job.dequeue_query_sort = :scheduled_at
  config.good_job.logger = CustomLogger.logger(
    source: "good_job",
    exclude_patterns: [/queues=scheduler/, /GoodJob destroyed \d+ preserved job execution records/]
  )

  max_threads = ENV.fetch("GOOD_JOB_MAX_THREADS", 10).to_i
  extra_threads = 2
  remaining_threads = [max_threads - extra_threads, 2].max
  high_threads = remaining_threads / 2
  default_threads = remaining_threads - high_threads

  config.good_job.max_threads = max_threads
  config.good_job.queues = "default:#{default_threads};high:#{high_threads};low:#{extra_threads - 1};scheduler:1"

  config.good_job.cron = {
    project_registration: {
      cron: AppConfig.project_registration_cron,
      class: "ProjectRegistrationJob",
      description: "Automatically scan for projects and register them if configuration file is present",
      enabled_by_default: -> { AppConfig.project_registration == "automatic" }
    },
    security_vulnerability_update: {
      cron: "every 12 hours",
      class: "Vulnerabilities::DbUpdateJob",
      description: "Update local copy of GitHub Advisory Database",
      enabled_by_default: -> { CredentialsConfig.github_access_token.present? }
    },
    dynamic_job_scheduler: {
      cron: "every 30 seconds",
      class: "Dependencies::UpdateJobSchedulerJob",
      description: "Schedule dependency update jobs based on their cron expressions"
    },
    log_entry_cleanup: {
      cron: "every day",
      class: "LogEntryCleanupJob",
      description: "Delete expired dependency update execution log entries"
    },
    state_sync: {
      cron: AppConfig.integrated? ? "every day" : "every 3 hours",
      class: "State::GlobalSyncJob",
      description: "Sync merge request state and project configuration state"
    }
  }
end

# Reduce verbosity of ActiveJob logs
ActiveJob::Base.logger = CustomLogger.logger(source: "active_job", log_level: "warn")
