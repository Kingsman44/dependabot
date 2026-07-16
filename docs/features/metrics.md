# Metrics

The application exposes [Prometheus](https://prometheus.io/)-compatible metrics at `/metrics`. Enable the endpoint with
[`SETTINGS__METRICS`](../config/environment.md#metrics). Metrics are disabled by default.

## Available metrics

| Metric | Type | Description |
| --- | --- | --- |
| `vulnerabilities` | Gauge | Number of vulnerable merge requests and vulnerability issues per project. |
