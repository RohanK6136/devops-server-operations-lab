# Zabbix versus Prometheus/Grafana and Uptime Kuma

## Recommendation for this lab

Keep **Prometheus + Grafana** as the primary metrics and dashboard stack because it is already integrated with the Docker and Kubernetes work. Use **Uptime Kuma** alongside it for simple endpoint availability and recovery notifications. Treat **Zabbix** as an optional, separate evaluation stack rather than running all monitoring systems permanently on the 4-vCPU / 6-GB training VM.

These tools overlap, but they do not have identical roles:

| Tool | Best fit | Strengths | Trade-offs |
|---|---|---|---|
| Prometheus | Metrics collection and alert rule evaluation | Pull-based metrics, exporter ecosystem, PromQL, labels and service discovery | Requires exporters and a separate notification route; retention/storage needs planning |
| Grafana | Dashboards and alert presentation | Flexible dashboards and alerting across Prometheus/Loki sources | Not itself a host metrics collector |
| Uptime Kuma | Simple synthetic uptime checks | HTTP/TCP/DNS checks, status pages and notification integrations | Not a replacement for detailed host/container metrics |
| Zabbix | Integrated infrastructure monitoring | Server/agent model, templates, discovery, SNMP and centralized event handling | Adds its own server, database and frontend components to operate |

## Optional Zabbix 8.0 LTS comparison stack

The repository includes docker-compose.zabbix.yml, based on the official Zabbix container images. Zabbix 8.0 LTS was released on 5 November 2026 and is listed by the project as supported through November 2031. See the [Zabbix lifecycle policy](https://www.zabbix.com/life_cycle_and_release_policy.html) and [official container installation guide](https://www.zabbix.com/documentation/current/en/manual/installation/install/containers).

This stack is separate from the default Compose file and is not started automatically. Start the main DevOps lab first (it creates the shared application network), then:

~~~bash
cp .env.zabbix.example .env.zabbix
# Edit .env.zabbix and set a unique ZABBIX_DB_PASSWORD.
docker compose --env-file .env.zabbix -f docker-compose.zabbix.yml config --quiet
docker compose --env-file .env.zabbix -f docker-compose.zabbix.yml up -d
~~~

Open the Zabbix web UI from the same machine at http://127.0.0.1:8090. Keep the UI local or behind an authenticated VPN/reverse proxy. The included Agent 2 container demonstrates agent communication; it sees its own container, not the Ubuntu host. To compare host metrics fairly, install a Zabbix Agent 2 on the Ubuntu host and register it with the Zabbix server using the lab's private Docker network or a deliberately configured host gateway.

## Fair comparison procedure

Run one metrics stack at a time on this small VM. Keep the three site containers and the request workload constant. For each stack, record:

1. Idle and peak CPU and memory (docker stats --no-stream, free -h, top).
2. Disk growth after the same test duration.
3. Time to discover and onboard a host/container.
4. Time to detect a stopped site and deliver an alert.
5. Dashboard usefulness for CPU, memory, disk, container state and HTTP availability.
6. Operational effort for configuration, upgrades, backups, retention and troubleshooting.
7. Whether the team needs agent-based/SNMP discovery or primarily exporter-based cloud-native metrics.

Do not publish a resource-efficiency claim until both tools have been measured against the same targets, scrape/check interval, retention, and test window. The six-gigabyte VM is a learning environment, not a sizing benchmark for production.

## Suggested decision

- **Current small cloud-native/container lab:** Prometheus + Grafana, with Uptime Kuma for endpoint checks.
- **Large traditional server estate, network equipment and SNMP discovery:** evaluate Zabbix 8.0 LTS as a consolidated alternative.
- Avoid keeping Prometheus/Grafana and Zabbix permanently active together unless the monitoring requirement justifies the additional database, server and maintenance overhead.
