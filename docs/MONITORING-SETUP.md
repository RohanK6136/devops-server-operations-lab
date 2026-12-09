# Monitoring, uptime and alert setup

## Included monitoring services

The default Compose stack contains:

- Prometheus — scrape and alert-rule evaluation.
- Alertmanager — groups, deduplicates and routes Prometheus alerts.
- Mailpit — local-only SMTP test inbox for Alertmanager notifications.
- Node Exporter — host CPU, memory, filesystem and related Linux metrics, plus PostgreSQL backup/restore status from its textfile collector.
- cAdvisor — container resource metrics. It is privileged and mounts host paths; review this before production use.
- PostgreSQL Exporter — database connection and database metrics.
- Blackbox Exporter — HTTP health probes for the reverse proxy, API and three sample websites.
- Grafana — provisioned dashboards and Prometheus datasource.
- Uptime Kuma — persisted HTTP/TCP/DNS availability monitors and notifications.

All management UIs are bound to 127.0.0.1 by default. Use an SSH tunnel, VPN or an authenticated HTTPS proxy to reach them remotely. Do not publish Grafana, Prometheus, Alertmanager, Mailpit, exporters or Uptime Kuma directly on the public internet. Mailpit's SMTP port is available only to containers on the private monitoring network.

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

The script checks Prometheus readiness, Grafana health, the Uptime Kuma UI, Alertmanager readiness and the Mailpit inbox. It then queries the Prometheus HTTP API and confirms that the expected scrape jobs are present and UP, and that all five configured internal Blackbox HTTP probes report success.

The script uses the default loopback ports from the Compose file (Prometheus 9090, Grafana 3000, Uptime Kuma 3001, Alertmanager 9094 and Mailpit 8026). For a different local port or address, override the corresponding environment variable. For example:

~~~bash
PROMETHEUS_PORT=19090 GRAFANA_PORT=13000 UPTIME_KUMA_PORT=13001 ALERTMANAGER_PORT=19094 MAILPIT_PORT=18026 ./ops/verify-monitoring.sh
~~~

A passing script confirms service reachability and current Prometheus probe results; it does not prove that Uptime Kuma monitors or notification destinations have been configured. Complete the Uptime Kuma monitor setup and DOWN/recovery notification drill described above.

## PostgreSQL backup and restore observability

The Node Exporter textfile collector reads operational metrics from `monitoring/node-exporter/textfile/`. The host backup scripts write an atomic `postgres_backup.prom` file containing the latest backup attempt status, last successful backup timestamp, last successful dump size, latest restore-test status, last successful restore-test timestamp and restored public-table count. Only this metrics directory is mounted into Node Exporter; the private `backups/` directory is not exposed to the monitoring container.

After a backup or restore-test run, verify that Node Exporter is exposing the values:

~~~promql
server_operations_postgres_backup_last_status
server_operations_postgres_backup_last_size_bytes
time() - server_operations_postgres_backup_last_success_timestamp_seconds
server_operations_postgres_restore_test_last_status
time() - server_operations_postgres_restore_test_last_success_timestamp_seconds
server_operations_postgres_restore_test_last_table_count
~~~

Prometheus alerts on missing metrics, failed attempts, backups older than 26 hours, and restore tests older than eight days. The Prometheus rule durations add a short grace period to avoid alerting on a job that is just finishing. Alerts are sent through Alertmanager to the local Mailpit test inbox by default.

The dashboard also displays backup age, last successful backup size, restore-test age and latest restore-test status. An absent metric means the exporter has not loaded the textfile, the directory mount/permissions are wrong, or the backup scripts have not yet written a metrics file. Run one local backup and one isolated restore test to initialise the values.

## Prometheus alerts and local email testing

Prometheus evaluates the alert rules in monitoring/prometheus/alerts.yml and sends firing/resolved alerts to Alertmanager at alertmanager:9093. Alertmanager groups and routes those alerts to Mailpit over the private Docker network. Mailpit stores the test messages locally; its UI is available at http://127.0.0.1:8026 and Alertmanager at http://127.0.0.1:9094.

To test the route without stopping an application or contacting an external mailbox, run:

~~~bash
./ops/send-test-alert.sh
~~~

Open the Mailpit inbox and confirm that DevOpsLabNotificationTest arrives as a firing notification. The test alert has a two-minute end time; after it resolves, confirm that the resolved notification also arrives. The command only submits a synthetic alert to the local Alertmanager API. It does not change application health or send real external email.

Mailpit is a development/test receiver, not a production SMTP relay. Do not put company recipients, customer data or real credentials in this configuration. Before production use, replace the Mailpit receiver with the company's approved SMTP or notification integration, store credentials in protected secret storage, and test delivery through the approved channel.

## Grafana-managed alert notifications

Prometheus-managed alerts described above use Alertmanager. Grafana-managed alert rules use Grafana's separate notification configuration.

To deliver local Grafana-managed alert notifications:
1. Fill the optional SMTP variables in .env with values from the approved email relay.
2. Set GRAFANA_SMTP_ENABLED=true.
3. Recreate Grafana only: docker compose up -d --no-deps grafana.
4. In Grafana → Alerting → Contact points, create the approved email contact point and use Test.
5. Configure notification policies and confirm that a test alert and resolved notification arrive.

Do not commit SMTP passwords, webhooks or other credentials. Tune thresholds only after collecting a representative baseline.

## Grafana Cloud Kubernetes monitoring

Kubernetes metrics/logs and cloud-side alerting are documented separately in KUBERNETES-OBSERVABILITY.md. That setup has its own secret-based Grafana Cloud authentication, dashboard and tested pod-readiness alert drill. The local Compose stack and Docker Desktop Kubernetes cluster are separate environments.
