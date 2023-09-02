# frozen_string_literal: true

return unless AppConfig.metrics

require "yabeda/sidekiq"
require "yabeda/prometheus"
require "yabeda/puma/plugin"

Prometheus::Client.config.data_store = Prometheus::Client::DataStores::DirectFileStore.new(
  dir: Rails.root.join(AppConfig.metrics_direct_store_path).to_s
)

# rubocop:disable Layout/LineLength, Metrics/BlockLength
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
            comment: "A counter of the total number of dependency update jobs executed.",
            tags: %i[project],
            aggregation: :sum
    counter :success_total,
            comment: "A counter of the total number of dependency update jobs without failures.",
            tags: %i[project],
            aggregation: :sum
    counter :failed_total,
            comment: "A counter of the total number of dependency update jobs with failures.",
            tags: %i[project],
            aggregation: :sum
  end

  collect do
    Project.each do |project|
      vulnerabilities.issue_count.set({ project: project.name }, MetricsHelper.active_vulnerability_issues(project))
      vulnerabilities.total_count.set({ project: project.name }, MetricsHelper.total_vulnerabilities(project))
      vulnerabilities.merge_request_count.set({ project: project.name }, MetricsHelper.active_vulnerability_merge_requests(project))
    end
  end
end
# rubocop:enable Layout/LineLength, Metrics/BlockLength
