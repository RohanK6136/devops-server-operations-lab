# Kubernetes observability — metrics, logs and alerting

## Environment

- Local learning cluster: Docker Desktop Kubernetes, context `docker-desktop`.
- Helm: v3.
- Grafana Kubernetes Monitoring chart: `grafana/k8s-monitoring` version `4.6.2`.
- Collector: Grafana Alloy.
- Metrics and logs are sent to Grafana Cloud using separate Kubernetes Secrets. Secret values and access-policy tokens must never be committed to this repository.

## Metrics collection

The Kubernetes monitoring installation collects the following core jobs:

- `integrations/kubernetes/cadvisor` — container CPU and memory.
- `integrations/kubernetes/kube-state-metrics` — Kubernetes object and readiness state.
- `integrations/kubernetes/kubelet` — kubelet metrics.
- `integrations/kubernetes/resources` — cluster resource metrics.

The cAdvisor label filtering was adjusted so that valid container series from the Docker Desktop environment were not dropped solely because container/image labels were empty. Following the adjustment, container CPU and working-set memory series were visible in Grafana Cloud.

### Useful PromQL

CPU cores by namespace and pod:

```promql
sum by (namespace, pod) (
  rate(container_cpu_usage_seconds_total{
    job="integrations/kubernetes/cadvisor",
    pod!=""
  }[5m])
)
```

Memory working set in MiB:

```promql
sum by (namespace, pod) (
  container_memory_working_set_bytes{
    job="integrations/kubernetes/cadvisor",
    pod!=""
  }
) / 1024 / 1024
```

Ready pods by namespace:

```promql
sum by (namespace) (
  kube_pod_status_ready{condition="true"}
)
```

Node readiness:

```promql
max by (node) (
  kube_node_status_condition{condition="Ready", status="true"}
)
```

## Centralized logs

Kubernetes pod log collection is enabled through the Kubernetes API using the Alloy logs collector. The Loki push credential is stored in a Kubernetes Secret in the monitoring namespace. Only the Secret name and key reference belong in configuration; never place the token itself in Helm values or source control.

The Loki data source is configured in Grafana Cloud. The direct Loki push endpoint accepted a test log with HTTP 204, and the test stream was queryable in Explore. A namespace-wide query also returned real pod log entries.

### Useful LogQL

All non-empty namespace streams:

```logql
{namespace=~".+"}
```

Search error-like text:

```logql
{namespace=~".+"} |~ "(?i)(error|failed|panic|fatal)"
```

Filter the API-server compaction warning:

```logql
{namespace="kube-system", container="kube-apiserver"} |= "required revision has been compacted"
```

Detected log severity should be checked against the original message. For example, Kubernetes klog messages beginning with `W` are warnings even if a downstream parser classifies the line as error.

## Dashboards and alerts

- Kubernetes baseline dashboard: `devops-lab-k8s-baseline`.
- Scrape-target alert checks for all four core Kubernetes monitoring jobs; missing targets and no-data are configured to notify.
- Email contact point was tested successfully.
- A controlled pod readiness exercise validated the not-ready alert path and recovery notification sequence.

## Known issue under investigation — etcd compaction watch warnings

On 03 Dec 2026, the Kubernetes API server readiness endpoint passed all detailed checks, including `etcd`, `etcd-readiness` and `informer-sync`. However, one five-minute API-server log sample contained 68 instances of:

```text
watch chan error: etcdserver: mvcc: required revision has been compacted
```

The etcd logs showed scheduled compactions completing in approximately 19–24 ms in the captured sample. The repeated watch-recovery pattern has not yet been attributed to a specific watcher or configured retention value. Treat this as an open investigation, not as a confirmed cluster outage and not as a resolved issue.

Do not manually compact or defragment etcd, restart the API server, or change retention settings without further evidence and a controlled change plan.

## Security and source-control boundaries

- Keep Grafana Cloud tokens in Kubernetes Secrets / protected secret storage.
- Do not commit kubeconfig files, local `.env` files, raw Secret YAML, tokens or private keys.
- Do not expose Prometheus, Grafana, exporters or Uptime Kuma publicly without authentication and network controls.
- The public Netlify page is a static presentation page. It links to authenticated Grafana views but does not proxy telemetry or expose credentials.
