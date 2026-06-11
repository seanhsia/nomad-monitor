# Nomad agent config (merged with the `-dev` flags from docker-compose).
# Dev mode runs a combined server + client.

# Dev mode otherwise binds only to 127.0.0.1, which is unreachable from the
# host port-mapping, from Prometheus, and from Consul's health checks.
# Bind to the container's eth0 IP (not 0.0.0.0) so the addresses Nomad
# advertises and registers as Consul health checks are actually routable.
# Docker's published-port NAT still forwards the host ports to this IP.
bind_addr = "{{ GetInterfaceIP \"eth0\" }}"

advertise {
  http = "{{ GetInterfaceIP \"eth0\" }}"
  rpc  = "{{ GetInterfaceIP \"eth0\" }}"
  serf = "{{ GetInterfaceIP \"eth0\" }}"
}

# Integrate with Consul so Nomad jobs register their services there,
# which Prometheus then discovers via consul_sd_configs.
consul {
  address = "consul:8500"

  # Auto-register Nomad's own server/client services in Consul.
  auto_advertise      = true
  server_auto_join    = true
  client_auto_join    = true
}

# Docker driver config.
plugin "docker" {
  config {
    # Stamp Nomad job/group/task/node names onto the Docker containers as
    # labels, so cAdvisor (and thus Prometheus) can attribute OOM events and
    # container stats back to the owning allocation.
    extra_labels = ["job_name", "task_group_name", "task_name", "namespace", "node_name"]

    # Required by the cadvisor / node-exporter system jobs, which need
    # privileged mode and read-only host path mounts (/proc, /sys, /, ...).
    allow_privileged = true
    volumes {
      enabled = true
    }
  }
}

# Expose Nomad metrics in Prometheus format at:
#   /v1/metrics?format=prometheus
telemetry {
  collection_interval        = "5s"
  disable_hostname           = true
  prometheus_metrics         = true
  publish_allocation_metrics = true
  publish_node_metrics       = true
}
