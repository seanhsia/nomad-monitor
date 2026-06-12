# Nomad + Consul + Prometheus + Grafana

A local observability stack:

### Core stack (Docker Compose)

| Service    | Role                                                         | URL                   |
|------------|--------------------------------------------------------------|-----------------------|
| Consul     | Service registry + Prometheus service discovery for jobs     | http://localhost:8500 |
| Nomad      | Scheduler (dev: server + client) exposing Prometheus metrics | http://localhost:4646 |
| Prometheus | Metrics collection                                           | http://localhost:9090 |
| Grafana    | Visualization (admin / admin)                                | http://localhost:3000 |

### Exporters (Nomad system jobs, not Compose services)

| Job             | Role                                                  | Discovery        |
|-----------------|-------------------------------------------------------|------------------|
| `node-exporter` | Host metrics + reliable kernel OOM-kill counter       | Consul (`metrics`) |
| `cadvisor`      | Per-container CPU/mem/throttle stats (best-effort OOM) | Consul (`metrics`) |

These run as **Nomad `system` jobs** (one instance per Nomad client), so they
register themselves in Consul exactly like any other Nomad workload — no static
Prometheus targets and no extra Compose services. They're reachable only on the
internal `monitoring` network; query their data through Prometheus/Grafana.

## How it fits together

```
              registers services            scrapes /v1/metrics
 Nomad jobs ───────────────────► Consul ◄───────────────── Prometheus ──► Grafana
 (incl. node-exporter             ▲    consul_sd_configs        │
  & cadvisor system jobs)         └───── discovers targets ─────┘
```

- **Nomad** runs with `telemetry { prometheus_metrics = true }`, exposing metrics
  at `/v1/metrics?format=prometheus`.
- **Nomad jobs** (including the `node-exporter` and `cadvisor` system jobs)
  register services in **Consul**. A service tagged `metrics` (or `prometheus`)
  becomes a Prometheus scrape target automatically.
- **Prometheus** scrapes the Nomad and Consul agents directly, and uses a single
  `consul_sd_configs` job to discover everything else dynamically. It relabels
  the Consul service name onto the Prometheus `job` label (so e.g. node-exporter
  data is queryable as `{job="node-exporter"}`).
- **Grafana** is pre-provisioned with the Prometheus datasource and two
  dashboards (see below).

## Dashboards

- **Nomad Overview** — high-level allocation/CPU/memory.
- **Nomad Detailed (Server / Scheduling / Allocations)** — three rows:
  1. **Nomad Server / Raft status** — server up, raft commit lag, applied vs
     last index, commit time, thread saturation, oldest log age.
  2. **Scheduling / Allocation status** — running/pending/blocked allocations,
     allocations by state, blocked evaluations, eval-broker & plan-queue depth.
  3. **Allocation resources** — OOM kills, CPU throttling
     (`nomad_client_allocs_cpu_throttled_periods` / `_throttled_time`), CPU used
     vs allocated (MHz) and as % of the limit, and memory usage vs limit.
     A `Nomad job` template variable filters the per-task panels.

### How OOM status is sourced

Nomad does **not** export an OOM metric, and cAdvisor frequently misses
short-lived OOM-killed containers (they're garbage-collected before a scrape).
So the **authoritative** OOM signal is the host kernel counter
`node_vmstat_oom_kill` from node-exporter (persistent, never misses). cAdvisor's
`container_oom_events_total` is shown alongside it for best-effort *per-task*
attribution when the container lives long enough. Nomad's own allocation events
also show `OOM Killed` in the UI / `nomad alloc status`.

To see the OOM panels light up, deploy the bundled stress job (32 MB limit,
allocates 256 MB):

```bash
export NOMAD_ADDR=http://localhost:4646
nomad job run jobs/examples/oom-test.nomad.hcl
nomad job stop -purge oom-test
```

## Quick start

```bash
docker compose up -d
```

That's it. The `nomad-bootstrap` one-shot container waits for Nomad, then
submits every job in `jobs/*.nomad.hcl` (currently `node-exporter` and
`cadvisor`), which self-register in Consul. It runs once and exits `0`.

Wait ~30s, then:
- Grafana → http://localhost:3000 (admin / admin)
- Prometheus targets (expect `node-exporter` & `cadvisor` discovered via Consul,
  all `up`) → http://localhost:9090/targets
- Consul services → http://localhost:8500/ui/dc1/services

> Jobs in `jobs/examples/` (e.g. `oom-test`) are **not** auto-applied — they're
> manual demos. Drop any new `*.nomad.hcl` into `jobs/` and it gets submitted on
> the next `docker compose up`. To re-run the bootstrap without restarting the
> stack: `docker compose up nomad-bootstrap`.
>
> No local Nomad CLI? Nomad binds to its container IP (not 127.0.0.1), so pipe a
> job in and point the CLI at it:
> ```bash
> docker exec -i nomad sh -c 'NOMAD_ADDR=http://$(hostname -i):4646 nomad job run -' < jobs/examples/oom-test.nomad.hcl
> ```
> Or just use the Nomad UI at http://localhost:4646.

## Service discovery, end to end

The `node-exporter` and `cadvisor` jobs each declare a `service { tags =
["metrics"] ... }` block, so Nomad registers them in Consul. Prometheus's single
`consul-services` scrape job keeps every Consul service tagged `metrics` and
scrapes it — confirm at http://localhost:9090/targets. To onboard your own
workload, just add the same kind of service block (next section).

## Tagging your own jobs for scraping

Add a `service` block tagged `metrics` (optionally with a `metrics_path=` tag).
Because Nomad here launches sibling containers on the host engine, the jobs join
the `monitoring` network and register their **driver** IP so Prometheus can
reach them (see `jobs/node-exporter.nomad.hcl` for the full pattern):

```hcl
config {
  network_mode = "nomad-monitor_monitoring"   # join the Prometheus network
}

service {
  name         = "my-app"
  port         = "8080"
  address_mode = "driver"                      # register the container IP
  tags         = ["metrics", "metrics_path=/custom/metrics"]
}
```

> **Querying Nomad alloc metrics:** the Nomad agent is scraped under
> `job="nomad"`, so Nomad's own `job` label (the Nomad job name) collides and
> Prometheus exposes it as **`exported_job`**. That's why the detailed dashboard
> filters per-task panels on `exported_job`, not `job`.

## Teardown

```bash
docker compose down          # keep data volumes
docker compose down -v       # also remove Prometheus/Grafana data
```

## Notes

- Nomad's Docker driver launches **sibling** containers on the host Docker
  engine (the socket is mounted), so jobs appear alongside the stack
  containers, not nested inside Nomad.
- This is a **dev-mode** setup (no ACLs, no TLS, in-memory state). Do not use
  as-is in production.
