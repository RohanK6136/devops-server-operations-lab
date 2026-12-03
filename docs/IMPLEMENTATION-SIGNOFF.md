# Implementation and manager demonstration checklist

Use this checklist to show that the project is working end to end, not merely that containers are running.

## 1. Deployment and network path

- [ ] Show docker compose ps and explain each service, health check, restart policy and resource limit.
- [ ] Open the operations dashboard and the Company, Shop and Admin sample routes.
- [ ] Trace Browser → Caddy (public profile only) → Nginx reverse proxy → individual site container or API.
- [ ] Show that the three sites are separate containers on the private app network.
- [ ] Show that Prometheus/Grafana/Uptime Kuma are loopback-only and not published to the public internet.
- [ ] If public deployment is enabled, show the DNS A/AAAA lookup, TLS certificate and Admin Basic Authentication prompt.

## 2. Monitoring and alerting

- [ ] Run ops/verify-monitoring.sh and confirm Prometheus, Grafana, Uptime Kuma, Alertmanager and Mailpit respond; all expected Prometheus targets and five Blackbox probes pass.
- [ ] Show Prometheus Targets: API, host, cAdvisor, PostgreSQL exporter, Alertmanager and Blackbox targets are UP.
- [ ] Run PromQL for host CPU/memory/filesystem, container CPU/memory and probe_success.
- [ ] Open the Grafana Server Operations Overview and Kubernetes Baseline dashboards.
- [ ] Open Grafana Explore and query a real Loki stream from the Kubernetes environment.
- [ ] Show a Prometheus alert routed through Alertmanager and confirm the firing/resolved test messages in the local Mailpit inbox.
- [ ] Show the Grafana-managed contact point and notification policy separately; send a test notification through its approved route.
- [ ] Show Uptime Kuma monitors for Company, Shop, Admin and API; test the alert notification.
- [ ] Stop one non-production sample site, observe the DOWN alert, restart it and verify recovery.

## 3. Security and recovery

- [ ] Run the Ansible playbook first with safe defaults and show Fail2ban/unattended-upgrades status.
- [ ] Confirm SSH public-key access in a second terminal before enabling UFW or disabling password authentication.
- [ ] Show UFW status and prove only required ports/sources are allowed.
- [ ] Run ops/backup-postgres.sh and verify dump plus SHA-256 sidecar.
- [ ] Run ops/restore-test.sh and show that a temporary database was restored and dropped without changing the live database.
- [ ] Show the installed backup/restore systemd timers and inspect journal output.
- [ ] Explain that off-host encrypted backup storage remains a separate requirement until provisioned.

## 4. CI/CD and infrastructure as code

- [ ] Show the latest successful GitHub Actions validation run.
- [ ] Explain that the Netlify site is only the static presentation hub.
- [ ] Show Terraform plan against the existing Multipass instance; the initial module is read-only.
- [ ] Show Ansible inventory/playbook and explain the explicit safety flags.
- [ ] If a separate reachable Linux host has been configured, run the manual SSH deployment workflow and verify remote health.

## 5. Performance and capacity evidence

Capture at least 15 minutes idle baseline and 15 minutes of a repeatable test workload. Use ops/capture-benchmark.sh for a snapshot, plus Grafana/Prometheus time-series for the full window.

Record:

| Metric | Evidence to capture |
|---|---|
| Host CPU | Average, p95 and peak utilization; compare idle/load |
| Host memory | Used/available memory, swap activity and OOM events |
| Disk | Used space, filesystem capacity, Docker image/volume growth |
| Container resources | CPU and memory per service; note any restarts/OOMKilled |
| HTTP availability | probe_success, p50/p95 response time and failed probes |
| Alerting | Detection time, notification delivery time and recovery/resolve time |
| Database | Backup duration, dump size, restore-test duration and row/table verification |
| Kubernetes | Pod readiness, node readiness, scrape health and log-ingestion status |

Do not quote old one-time figures as current performance. The workbook snapshot of CPU ~2.55%, RAM 20.6% and disk 20.5% was measured at an earlier point in the training VM and is not a production benchmark.

## Suggested acceptance gates

- All eight local checks in ops/verify-stack.sh pass.
- Required Prometheus targets are UP and Blackbox probe_success is 1 for all five internal targets.
- Uptime Kuma sends both DOWN and recovery notifications during the controlled drill.
- A test alert reaches the approved contact point.
- Backup checksum and isolated restore test pass.
- SSH and firewall settings are validated without losing the management session.
- If public deployment is required, the domain resolves to the correct public host, HTTPS is valid and Admin Basic Authentication works.
- CI passes and the final deployment SHA is recorded.

The repository is a training proof of concept until an external production host, domain, approved notification channel, backup destination and access policy have been configured and formally accepted.
