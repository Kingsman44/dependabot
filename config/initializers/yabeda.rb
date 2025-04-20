# frozen_string_literal: true

# Load metrics only on web containers
return unless AppConfig.app_component == "web" && AppConfig.metrics?

ENV["YABEDA_SIDEKIQ_COLLECT_CLUSTER_METRICS"] = "true"

require "yabeda/sidekiq"

Yabeda.configure do
  aggregation = { aggregation: :most_recent }

  group :vulnerabilities do
    opts = { tags: %i[project severity], **aggregation }

    gauge(:issue_count, comment: "Number of active vulnerability issues", **opts)
    gauge(:merge_request_count, comment: "Number of open merge requests fixing vulnerability", **opts)
    gauge(:total_count, comment: "Total number of vulnerabilities detected", **opts)
  end

  group :update_runs do
    gauge(:last_update_run_at, comment: "Last update run at in seconds since epoch", tags: %i[project], **aggregation)
  end

  collect do
    Metrics::UpdateRun.call
    Metrics::VulnerabilityCounts.call
  end
end
