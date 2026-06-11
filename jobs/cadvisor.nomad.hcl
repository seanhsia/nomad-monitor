# cAdvisor as a Nomad SYSTEM job: runs one instance on every Nomad client.
# It registers itself in Consul (tag `metrics`) so Prometheus discovers it via
# consul_sd_configs. Provides per-container CPU/memory/throttling stats and
# (best-effort) per-task OOM events, correlated via the com.hashicorp.nomad.*
# labels Nomad stamps on each container.
#
#   nomad job run jobs/cadvisor.nomad.hcl

job "cadvisor" {
  datacenters = ["dc1"]
  type        = "system"

  group "cadvisor" {
    task "cadvisor" {
      driver = "docker"

      config {
        image        = "gcr.io/cadvisor/cadvisor:v0.49.1"
        network_mode = "nomad-monitor_monitoring"
        privileged   = true
        args = [
          "--docker_only=true",
          "--housekeeping_interval=10s",
        ]
        volumes = [
          "/:/rootfs:ro",
          "/var/run:/var/run:ro",
          "/sys:/sys:ro",
          "/var/lib/docker/:/var/lib/docker:ro",
        ]
        devices = [
          { host_path = "/dev/kmsg" },
        ]
      }

      service {
        name         = "cadvisor"
        port         = "8080"
        address_mode = "driver"
        tags         = ["metrics"]

        check {
          type         = "http"
          port         = "8080"
          address_mode = "driver"
          path         = "/healthz"
          interval     = "10s"
          timeout      = "3s"
        }
      }

      resources {
        cpu    = 200
        memory = 128
      }
    }
  }
}
