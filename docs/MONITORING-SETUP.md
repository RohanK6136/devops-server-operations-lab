# Monitoring, uptime and alert setup

## Included monitoring services

The default Compose stack contains:

- Prometheus — scrape and alert-rule evaluation.
- Node Exporter — host CPU, memory, filesystem and related Linux metrics.
- cAdvisor — container resource metrics. It is privileged and mounts host paths; review this before production use.
- PostgreSQL Exporter — database connection and database metrics.
- Blackbox Exporter — HTTP health probes for the reverse proxy, API and three sample websites.
- Grafana — provisioned dashboards and Prometheus datasource.
- Uptime Kuma — persisted HTTP/TCP/DNS availability monitors and notifications.

All management UIs are bound to 127.0.0.1 by default. Use an SSH tunnel, VPN or an authenticated HTTPS proxy to reach them remotely. Do not publish Grafana, Prometheus, exporters or Uptime Kuma directly on the public internet.

## Uptime Kuma — add application availability monitors

1. Start the Compose stack and open http://127.0.0.1:3001 from the VM host or through an SSH tunnel.
2. Create a strong administrator account and enable two-factor authentication where available.
3. Add HTTP monitors at a 60-second interval. Uptime Kuma shares the private app network, so use these service URLs:

| Monitor name | URL |
|---|---|
| Reverse proxy | http://web/health |
| Company website | http://company/health |
| Shop website | http://shop/health |
| Admin sample | http://admin/health |
| API liveness | http://api:3000/health |

4. Configure a notification provider approved for the project (for example, SMTP or an approved Teams/Slack integration).
5. Send a test notification and confirm it reaches the intended recipient.
6. In the local training environment only, stop one sample site container, verify the DOWN notification, restart it and verify the recovery notification.

Do not add the private Multipass address as a public uptime target. For external monitoring, add the real HTTPS domain health URLs after the public DNS/TLS deployment has been configured.

## Prometheus Blackbox probes

The Prometheus job blackbox-web probes the internal health endpoints for the reverse proxy, API, Company, Shop and Admin sample sites. Inspect http://127.0.0.1:9090/targets and query:

~~~promql
probe_success
~~~

A value of 1 indicates the most recent probe succeeded; 0 indicates a failed probe. The alert rules include PublicProbeFailed with a short pending period so a brief network blip does not page immediately.

## Verify the local monitoring stack

After the Compose services are running, execute:

~~~bash
./ops/verify-monitoring.sh
~~~

The script checks the Prometheus readiness endpoint, Grafana health API and Uptime Kuma web interface. It then queries the Prometheus HTTP API and confirms that the expected scrape jobs are present and UP, and that all five configured internal Blackbox HTTP probes report success.

The script uses the default loopback ports from the Compose file (Prometheus 9090, Grafana 3000 and Uptime Kuma 3001). For a different local port or address, override the corresponding environment variable. For example:

~~~bash
PROMETHEUS_PORT=19090 GRAFANA_PORT=13000 UPTIME_KUMA_PORT=13001 ./ops/verify-monitoring.sh
~~~

A passing script confirms service reachability and current Prometheus probe results; it does not prove that Uptime Kuma monitors or notification destinations have been configured. Complete the Uptime Kuma monitor setup and DOWN/recovery notification drill described above.

## Grafana alerts and notifications

Prometheus alert rules cover missing scrape targets, HTTP probe failures, host CPU/memory/filesystem pressure and PostgreSQL exporter connectivity.

To deliver local Grafana alert notifications:
1. Fill the optional SMTP variables in .env with values from the approved email relay.
2. Set GRAFANA_SMTP_ENABLED=true.
3. Recreate Grafana only: docker compose up -d --no-deps grafana.
4. In Grafana → Alerting → Contact points, create the approved email contact point and use Test.
5. Configure notification policies and confirm that a test alert and resolved notification arrive.

Do not commit SMTP passwords, webhooks or other credentials. Tune thresholds only after collecting a representative baseline.

## Grafana Cloud Kubernetes monitoring

Kubernetes metrics/logs and cloud-side alerting are documented separately in KUBERNETES-OBSERVABILITY.md. That setup has its own secret-based Grafana Cloud authentication, dashboard and tested pod-readiness alert drill. The local Compose stack and Docker Desktop Kubernetes cluster are separate environments.
