# Leadership demo — DevOps Operations Lab

## Purpose

Present a practical, isolated DevOps/SRE proof-of-concept showing how service health, infrastructure metrics, Kubernetes signals, centralized logs, alerts and runbooks fit together. This lab is not deployed to a company production server.

## Demo links

- Showcase: https://devops-operations-demo.netlify.app/
- Kubernetes baseline dashboard: https://petitetamale3395.grafana.net/d/devops-lab-k8s-baseline
- Grafana Explore: https://petitetamale3395.grafana.net/explore
- Scrape-target alert: https://petitetamale3395.grafana.net/alerting/grafana/fe576a7c-e848-48a5-bd53-8d8782a8a952/view
- Source repository: https://github.com/RohanK6136/devops-server-operations-lab

Grafana links require an authenticated Grafana Cloud session.

## Suggested 8–10 minute walkthrough

1. **Architecture (1–2 min):** Workloads send metrics and logs to separate collectors. Prometheus-compatible metrics and Loki logs are explored in Grafana Cloud.
2. **Metrics (2 min):** Open the Kubernetes baseline dashboard. Explain CPU by pod, memory working set, ready pods by namespace and node readiness.
3. **Logs (2 min):** Open Explore, select the Loki data source and run:
   ```logql
   {namespace=~".+"}
   ```
   Expand a result and show namespace, pod, container and service labels.
4. **Alerting (2 min):** Show the Kubernetes scrape-target alert and explain the email contact point. Describe the completed controlled readiness-probe incident drill: the not-ready alert fired, the probe was repaired, the test workload recovered and the temporary namespace was removed.
5. **Operational judgement (1–2 min):** Explain the open API-server watch-warning investigation. The API server passed its detailed readiness checks, but repeated etcd compacted-revision watch warnings were recorded. The issue is being investigated; no disruptive restart or retention change has been applied.

## Verified outcomes recorded on 03 Dec 2026

- The four core Kubernetes metric scrape jobs had previously been confirmed healthy: cAdvisor, kube-state-metrics, kubelet and resources.
- The Kubernetes baseline Grafana dashboard was created.
- A Grafana-managed scrape-target-missing rule and email notification route were configured; test email notifications were received.
- The controlled Kubernetes pod-readiness test caused the not-ready alert to fire; the probe was corrected and the temporary test namespace was cleaned up.
- A direct Loki push test returned HTTP 204.
- The test stream was searchable in Grafana Explore.
- A namespace-wide Loki query returned actual Kubernetes pod log entries.

These are recorded validation outcomes, not an assertion that the public static site exposes live telemetry. Check Grafana before a presentation for current values and availability.

## Pre-demo checklist

- Sign in to Grafana Cloud and open the metrics dashboard.
- Open Grafana Explore, select the Loki data source and run the query above.
- Open the scrape-target alert rule.
- Keep this public showcase in one tab and Grafana Cloud in another.
- Do not display credentials, access tokens, Kubernetes Secrets or personal notification details.
- Do not trigger a failure simulation on the cluster during the leadership demo.

## Local Docker Compose demonstration

From the lab repository directory, use the following only when the local Compose environment is configured:

```bash
docker compose ps
curl -i http://127.0.0.1:8080/health
docker compose logs --tail=80 api web
```

A controlled local API stop/start exercise is documented in the earlier runbook/demo script. Do not run it against a production system.

## Current investigation — keep visible

The Docker Desktop Kubernetes API server passed its detailed `/readyz?verbose` checks on 03 Dec 2026, including etcd and etcd-readiness. A later five-minute API-server log sample contained 68 occurrences of:

```text
watch chan error: etcdserver: mvcc: required revision has been compacted
```

The etcd logs showed scheduled compactions completing. The reason these watchers repeatedly encounter compacted revisions has not yet been established. Continue collecting API-server and etcd metrics/logs before considering configuration changes. Do not manually compact etcd or restart control-plane components as a first response.
