# Consul agent config (merged with the `-dev` flags from docker-compose).
# Exposes Consul's own metrics in Prometheus format and keeps them
# retained long enough for Prometheus to scrape.

telemetry {
  prometheus_retention_time = "24h"
  disable_hostname          = true
}
