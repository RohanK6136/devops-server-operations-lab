# V2 local Docker Compose profile

This profile runs the repository's 15-service operations stack beside an existing `server-operations-lab` project without sharing its named volumes or application network. It is intended for local validation and demonstration, not public production hosting.

## What is isolated

- Compose project: `server-operations-lab-v2`
- Application: `http://127.0.0.1:8088`
- Prometheus: `http://127.0.0.1:9091`
- Grafana: `http://127.0.0.1:3002`
- Alertmanager: `http://127.0.0.1:9094`
- Uptime Kuma: `http://127.0.0.1:3003`
- Mailpit: `http://127.0.0.1:8026`

All published management and application ports bind to loopback by default. The Compose project name prefixes its named volumes and generated networks. The application network no longer has a fixed global name, so the V2 API cannot accidentally attach to the original project's app network.

## Start V2

From the repository root:

~~~bash
cp .env.v2.example .env.v2
# Replace POSTGRES_PASSWORD and GRAFANA_ADMIN_PASSWORD with unique random values.
# Do not commit .env.v2 or share its contents.
chmod 600 .env.v2

docker compose --env-file .env.v2 -f docker-compose.yml -f docker-compose.wsl.yml -p server-operations-lab-v2 config --quiet
docker compose --env-file .env.v2 -f docker-compose.yml -f docker-compose.wsl.yml -p server-operations-lab-v2 up -d --build
docker compose --env-file .env.v2 -p server-operations-lab-v2 ps
~~~

The sample passwords are placeholders and must be replaced before starting. The .env.v2 file is ignored by Git.

## Node Exporter on Docker Desktop + WSL2

The native-Linux Node Exporter service mounts the host root filesystem with shared propagation and enables the filesystem collector. Docker Desktop's WSL2 bind-mount view can reject shared propagation or expose duplicate filesystem mount entries, causing Node Exporter scrapes to fail.

Use the WSL2 Compose override for this environment:

~~~bash
docker compose -f docker-compose.yml -f docker-compose.wsl.yml config --quiet
docker compose -f docker-compose.yml -f docker-compose.wsl.yml up -d --no-deps node-exporter
docker compose -f docker-compose.yml -f docker-compose.wsl.yml logs --tail=40 node-exporter
~~~

For the V2 project, include `--env-file .env.v2 -p server-operations-lab-v2` in those commands. The WSL2 override reads host CPU and memory through the mounted proc/sys paths and reads the backup metrics textfile directory. It intentionally disables the filesystem, netstat and softnet collectors because the Docker Desktop WSL mount namespace causes duplicate filesystem series and missing softnet/netstat proc files.

**WSL2 limitation:** host filesystem/disk metrics are not collected by this Node Exporter override, so the `HostDiskPressure` rule will not have data in this mode. Native Linux keeps the full filesystem collector. For disk monitoring on a Windows host, configure Windows Exporter or another Windows-aware storage collector separately.

Do not combine the WSL2 override with the `native-linux` cAdvisor profile. Continue to use `ops/start-cadvisor-docker-desktop.ps1` for cAdvisor container metrics.

## cAdvisor on Docker Desktop + WSL2

Docker Desktop runs its Linux Engine in its own managed environment. Starting cAdvisor through a bind-mounted Compose service from a WSL distribution can expose the WSL filesystem instead of the Docker Engine's container storage. In that case Prometheus may scrape cAdvisor successfully while receiving only root-cgroup metrics.

For this reason, the Compose-managed cAdvisor service is behind the `native-linux` profile. On Docker Desktop + WSL2, start the V2 Compose stack without that profile, then launch cAdvisor from Windows PowerShell using the repository helper.

From the Ubuntu WSL repository root, after the V2 monitoring network has been created:

~~~bash
PS_SCRIPT=$(wslpath -w "$PWD/ops/start-cadvisor-docker-desktop.ps1")
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$PS_SCRIPT" -ProjectName server-operations-lab-v2
~~~

The helper pulls `ghcr.io/google/cadvisor:v0.61.1`, creates the cAdvisor container on the V2 monitoring network with the Docker Desktop host mounts, and gives it the network alias `cadvisor` used by Prometheus. It replaces only the dedicated cAdvisor helper container; it does not restart Prometheus, Grafana, PostgreSQL or the application services.

For the original Compose project, pass `-ProjectName server-operations-lab`. Run the helper again after bringing the Compose project down and recreating its networks. To inspect the collector from PowerShell:

~~~powershell
docker ps --filter "name=cadvisor"
docker logs --tail=40 server-operations-lab-v2-cadvisor-host
~~~

After the helper reports a running container, verify from WSL:

~~~bash
query_prom 'up{job="containers"}'
query_prom 'count by (id) (container_cpu_usage_seconds_total{job="containers"})'
query_prom 'count by (name) (container_cpu_usage_seconds_total{job="containers"})'
~~~

Expected: multiple container series and container names, not only the root cgroup with `id="/"`.

## Validate application and monitoring

~~~bash
./ops/verify-stack.sh http://127.0.0.1:8088

PROMETHEUS_URL=http://127.0.0.1:9091 \
GRAFANA_URL=http://127.0.0.1:3002 \
UPTIME_KUMA_URL=http://127.0.0.1:3003 \
ALERTMANAGER_URL=http://127.0.0.1:9094 \
MAILPIT_URL=http://127.0.0.1:8026 \
./ops/verify-monitoring.sh
~~~

The monitoring verifier checks service reachability, expected scrape jobs and the five internal Blackbox probes. Configure Uptime Kuma monitors and complete DOWN/recovery notification tests separately; a healthy UI response alone does not prove those monitors are configured.

## WSL filesystem alert correction

The host disk-pressure alert and Grafana filesystem panel exclude the WSL kernel-header mount under `/usr/src/linux-headers-*` and Docker-managed mount paths. This prevents a full, read-only kernel-header mount from being reported as host-root disk pressure. The Grafana panel retains the `mountpoint` label so each included filesystem is visible separately.

The filter does not hide the WSL root filesystem or Windows-mounted filesystems such as `/mnt/c`.

## Separate lifecycle

Start, inspect and stop only this profile with the same project name and env file:

~~~bash
docker compose --env-file .env.v2 -p server-operations-lab-v2 ps
docker compose --env-file .env.v2 -p server-operations-lab-v2 logs --tail=100
docker compose --env-file .env.v2 -p server-operations-lab-v2 down
~~~

Do not add `-v` to `down` unless you intentionally want to delete this project's persistent volumes. The original project is separate; do not change its volumes or bring it down while working with V2.

## Production boundary

This profile is loopback-only by default and is not a public production deployment. A reachable Linux Docker host, secured DNS/HTTPS ingress, an approved notification destination, backup storage and access policy are required before production use.

## Container resource dashboard and Prometheus memory alerts

The provisioned **Server Operations Overview** dashboard includes V2 container CPU, memory working set, network receive/transmit throughput and filesystem read/write throughput panels. Container views are filtered to names matching `server-operations-lab-v2-.*`, so other Compose projects on the same Docker Engine are not mixed into the V2 graphs.

The dashboard also shows the number of V2 containers exposing cAdvisor metrics and Prometheus container memory as a percentage of its configured Docker memory limit. The Prometheus memory panel and Prometheus alert rules use the cAdvisor series for `server-operations-lab-v2-prometheus-1`.

Two Prometheus rules are provisioned in `monitoring/prometheus/alerts.yml`:

- `PrometheusContainerMemoryWarning`: above 80% of the configured container memory limit for 5 minutes.
- `PrometheusContainerMemoryCritical`: above 90% for 2 minutes.

Alert notifications follow the existing Alertmanager receiver configuration and are delivered to the local Mailpit inbox. The rules need to be loaded by Prometheus after updating the local checkout; see the reload instructions below.

After pulling dashboard and rule updates, validate the rule file and reload Prometheus from WSL:

~~~bash
docker compose --env-file .env.v2 -p server-operations-lab-v2 \
  exec -T prometheus promtool check rules /etc/prometheus/alerts.yml

curl -fsS -X POST http://127.0.0.1:9091/-/reload
~~~

Open Grafana at `http://127.0.0.1:3002/d/server-ops-overview/server-operations-overview`. Allow one or two scrape/evaluation intervals for fresh data to appear. The Prometheus memory alert uses a 5-minute warning and 2-minute critical pending period, so notifications are not immediate.
