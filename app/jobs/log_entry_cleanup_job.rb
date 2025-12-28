# frozen_string_literal: true

# Cleanup expired log entries based on expire_run_data configuration
class LogEntryCleanupJob < ApplicationJob
  self.good_job_labels = ["log_cleanup"]

  queue_as :low

  good_job_control_concurrency_with(total_limit: 1, key: "log_entry_cleanup")

  # Delete log entries older than configured expiration time
  #
  # @return [void]
  def perform
    run_within_context({ job: "log-entry-cleanup" }) do
      log(:info, "Starting expired log entry cleanup")
      cutoff_time = Time.zone.now - UpdaterConfig.expire_run_data.seconds
      deleted_count = Update::LogEntry.where(created_at: ...cutoff_time).delete_all
      log(:info, "Deleted #{deleted_count} expired log entries older than #{cutoff_time}")
    rescue StandardError => e
      log_error(e, message_prefix: "Log entry cleanup job failed")
      raise
    end
  end
end
