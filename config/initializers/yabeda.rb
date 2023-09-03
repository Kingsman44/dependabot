# frozen_string_literal: true

return unless AppConfig.metrics?

ENV["YABEDA_SIDEKIQ_DECLARE_PROCESS_METRICS"] = "false"
# Report cluster metrics from web container only
ENV["YABEDA_SIDEKIQ_COLLECT_CLUSTER_METRICS"] = Sidekiq.server? ? "false" : "true"

require "yabeda/sidekiq"
require "yabeda/prometheus"

# rubocop:disable Metrics/BlockLength
Yabeda.configure do
  group :vulnerabilities do
    gauge :issue_count,
          comment: "Number of active vulnerability issues",
          tags: %i[project],
          aggregation: :most_recent
    gauge :merge_request_count,
          comment: "Number of open merge requests fixing vulnerability",
          tags: %i[project],
          aggregation: :most_recent
    gauge :total_count,
          comment: "Total number of vulnerabilities detected",
          tags: %i[project],
          aggregation: :most_recent
  end

  group :jobs do
    counter :executed_total,
            comment: "Total number of dependency update jobs executed in current run",
            tags: %i[project],
            aggregation: :sum
    counter :success_total,
            comment: "Number of dependency update jobs without failures in current run",
            tags: %i[project],
            aggregation: :sum
    counter :failed_total,
            comment: "Number of dependency update jobs with failures in current run",
            tags: %i[project],
            aggregation: :sum
  end

  collect do
    Project.each do |project|
      label = { project: project.name }

      vulnerabilities.issue_count.set(label, MetricsHelper.active_vulnerability_issues(project))
      vulnerabilities.total_count.set(label, MetricsHelper.total_vulnerabilities(project))
      vulnerabilities.merge_request_count.set(label, MetricsHelper.active_vulnerability_merge_requests(project))
    end
  end
end
# rubocop:enable Metrics/BlockLength
