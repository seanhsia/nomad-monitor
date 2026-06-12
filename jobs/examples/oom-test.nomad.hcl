# Deliberately OOM-killed job to validate the OOM panel.
# Allocates ~256MB against a 32MB limit, so the kernel OOM-kills it.
#   nomad job run    jobs/oom-test.nomad.hcl
#   nomad job stop -purge oom-test
job "oom-test" {
  datacenters = ["dc1"]
  type        = "batch"

  group "hog" {
    reschedule {
      attempts  = 0
      unlimited = false
    }
    restart {
      attempts = 0
      mode     = "fail"
    }

    task "stress" {
      driver = "docker"

      config {
        image   = "polinux/stress"
        command = "stress"
        args    = ["--vm", "1", "--vm-bytes", "256M", "--vm-hang", "0", "--timeout", "60s"]
      }

      resources {
        cpu    = 100
        memory = 32
      }
    }
  }
}
