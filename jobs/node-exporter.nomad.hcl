# node-exporter as a Nomad SYSTEM job: runs one instance on every Nomad client.
# It registers itself in Consul (tag `metrics`), so Prometheus discovers it via
# consul_sd_configs — no static target needed.
#
# Mounts the host /proc so the kernel OOM-kill counter (node_vmstat_oom_kill)
# and real host CPU/memory metrics are exposed.
#
#   nomad job run jobs/node-exporter.nomad.hcl

job "node-exporter" {
  datacenters = ["dc1"]
  type        = "system"

  group "exporter" {
    task "node-exporter" {
      driver = "docker"

      config {
        image = "prom/node-exporter:v1.8.2"
        # Join the compose network so Prometheus can reach the container's IP.
        network_mode = "nomad-monitor_monitoring"
        args = [
          "--path.procfs=/host/proc",
          "--path.sysfs=/host/sys",
          "--path.rootfs=/rootfs",
        ]
        # Read-only host mounts (require volumes.enabled in the docker plugin).
        volumes = [
          "/proc:/host/proc:ro",
          "/sys:/host/sys:ro",
          "/:/rootfs:ro",
        ]
      }

      service {
        name         = "node-exporter"
        port         = "9100"
        address_mode = "driver"
        tags         = ["metrics"]

        check {
          type         = "http"
          port         = "9100"
          address_mode = "driver"
          path         = "/metrics"
          interval     = "10s"
          timeout      = "2s"
        }
      }

      resources {
        cpu    = 100
        memory = 64
      }
    }
  }
}
