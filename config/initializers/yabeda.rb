# frozen_string_literal: true

# Load metrics only on web containers
return unless AppConfig.app_component == "web" && AppConfig.metrics?

ENV["YABEDA_SIDEKIQ_COLLECT_CLUSTER_METRICS"] = AppConfig.metrics_collect_sidekiq_cluster_info.to_s

require "yabeda/sidekiq"

Yabeda.configure do
  aggregation = { aggregation: :most_recent }

  group :vulnerabilities do
    opts = { tags: %i[project severity status], **aggregation }

    gauge(:issue_count, comment: "Number of vulnerability issues", **opts)
    gauge(:merge_request_count, comment: "Number of open requests fixing vulnerability", **opts)
  end

  group :update_runs do
    gauge(
      :last_update_run_at,
      comment: "Last update run for project ecosystem in seconds since epoch",
      tags: %i[project ecosystem],
      **aggregation
    )
    gauge(
      :last_update_run_duration,
      comment: "Last update run duration for project ecosystem in seconds",
      tags: %i[project ecosystem],
      **aggregation
    )
  end

  collect do
    Metrics::UpdateRun.call
    Metrics::VulnerabilityCounts.call
  end
end
