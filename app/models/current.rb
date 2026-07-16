# frozen_string_literal: true

class Current < ActiveSupport::CurrentAttributes
  IGNORE_LOG_ENTRIES = [
    "Fetching updater container log", "waiting...",
    "warning: parser/current",
    "please see https://github.com/whitequark/parser#compatibility-with-ruby-mri"
  ].freeze

  attribute :session, :update_run, :job_labels, :gitlab_client
  attribute :update_logs, default: -> { [] }
  attribute :milestones, default: -> { {} }

  delegate :user, to: :session, allow_nil: true

  def gitlab_client=(client)
    return unless client.nil?

    super
  end

  def update_run=(run)
    job = run.job
    Sentry.set_context("run", { run_id: run.id })
    Sentry.set_tags(
      job_id: job.id,
      project: job.project.name,
      package_ecosystem: job.package_ecosystem
    )

    super
  end

  before_reset(:update_logs) do
    next if update_run.nil?

    logs = update_logs
           .reject { |log| IGNORE_LOG_ENTRIES.any? { |entry| log[:message].include?(entry) } } # rubocop:disable Style/ArrayIntersect -- false positive
           .map do |log|
             level = LogLevel.to_numeric(log[:level])
             message = log[:message]
                       .strip
                       .capitalize
                       .then { |msg| "[#{log[:app_component]}]: #{msg}" }

             { message: message, level: level, timestamp: log[:timestamp] }
           end

    update_run.save_log_entries!(logs)
  end
end
