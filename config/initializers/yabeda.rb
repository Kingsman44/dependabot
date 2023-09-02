# frozen_string_literal: true

return unless AppConfig.metrics

Prometheus::Client.config.data_store = Prometheus::Client::DataStores::DirectFileStore.new(
  dir: Rails.root.join(AppConfig.metrics_direct_store_path).to_s
)

# rubocop:disable Layout/LineLength
Yabeda.configure do
  group :vulnerability

  gauge :issue_count, comment: "Number of active vulnerability issues", tags: %i[project], aggregation: :most_recent
  gauge :merge_request_count, comment: "Number of open merge requests fixing vulnerability", tags: %i[project], aggregation: :most_recent
  gauge :total_count, comment: "Total number of vulnerabilities detected", tags: %i[project], aggregation: :most_recent

  collect do
    Project.each do |project|
      vulnerability.issue_count.set({ project: project.name }, MetricsHelper.active_vulnerability_issues(project))
      vulnerability.total_count.set({ project: project.name }, MetricsHelper.total_vulnerabilities(project))
      vulnerability.merge_request_count.set({ project: project.name }, MetricsHelper.active_vulnerability_merge_requests(project))
    end
  end
end
# rubocop:enable Layout/LineLength
