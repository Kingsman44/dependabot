# Metrics

Application exposes several metrics that can be used to monitor its health and performance using [Prometheus](https://prometheus.io/) scraping. Metrics are exposed on `/metrics` endpoint if [`metrics`](../config/environment.md#metrics) option is enabled. Metrics are disabled by default.

## Type of Metrics

Following metrics are exposed.

### Generic metrics

* [puma webserver](https://github.com/yabeda-rb/yabeda-puma-plugin#metrics) related metrics
* [sidekiq jobs](https://github.com/yabeda-rb/yabeda-sidekiq) related metrics

### Custom app metrics

* `vulnerabilities` gauge - number of merge requests with vulnerabilities and number of vulnerability issues per project
* `jobs` counter - number of passed and failed jobs executed per project
