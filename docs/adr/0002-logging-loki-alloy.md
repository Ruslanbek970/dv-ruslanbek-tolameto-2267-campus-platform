# 0002. Central logging with Grafana Loki + Grafana Alloy

- Status: accepted
- Variant: `logging_stack = loki-alloy`

## Context
The app writes one JSON line per request with a `request_id`. We need all pod logs in one place,
a query that follows one request, and a defined retention, without paying for a log service.

## Decision
- **Grafana Alloy** as a DaemonSet tails `/var/log/pods/*` on every node, adds `namespace`,
  `pod`, `container`, `app`, `node` labels, promotes `level` from the JSON, and pushes to Loki.
- **Loki** in single-binary mode with a 10 GiB PVC on the private node (filesystem storage,
  TSDB index, schema v13).
- **Retention: 7 days** (`limits_config.retention_period: 168h`, compactor retention on).
  Logs are for debugging recent incidents; 7 days covers a week of on-call and a weekend, keeps
  the disk under 10 GiB, and anything that must be kept longer (metrics, backups) is stored
  elsewhere with its own retention.
- Grafana (same instance as for metrics) is the query UI.

Query that follows one request:
```logql
{namespace="dv-ruslanbek-tolameto-2267-prod", container="app"} | json | request_id="<id>"
```

## Alternatives
- **Fluent Bit -> CloudWatch Logs**: managed, but per-GB ingestion cost and a second UI.
- **ELK/OpenSearch**: too heavy for two small nodes.

## Consequences
+ One UI (Grafana) for metrics, logs and SQL; LogQL `| json` reads the structured fields.
- Loki is a single replica on local storage: losing the agent's disk loses the logs (not the data).
