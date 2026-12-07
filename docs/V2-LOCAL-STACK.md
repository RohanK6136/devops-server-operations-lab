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

docker compose --env-file .env.v2 -p server-operations-lab-v2 config --quiet
docker compose --env-file .env.v2 -p server-operations-lab-v2 up -d --build
docker compose --env-file .env.v2 -p server-operations-lab-v2 ps
~~~

The sample passwords are placeholders and must be replaced before starting. The .env.v2 file is ignored by Git.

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
