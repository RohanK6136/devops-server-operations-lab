# DevOps Server Operations Lab

A practical DevOps/SRE training and deployment repository for a multi-site Docker environment, Linux server operations, monitoring, alerting, recovery and infrastructure automation.

**Leadership showcase:** https://devops-operations-demo.netlify.app/  
**Implementation guide:** docs/FULL-IMPLEMENTATION-GUIDE.md  
**Deployment setup:** docs/DEPLOYMENT-SETUP.md

## Included

- Ubuntu 24.04 / Multipass inventory with Terraform (read-only by default).
- Three separately served Company, Shop and Admin sample websites.
- Nginx reverse proxy routes for /company/, /shop/, /admin/ and /api/.
- Node API, persistent PostgreSQL and health/readiness endpoints.
- Prometheus, Alertmanager, Node Exporter, cAdvisor, PostgreSQL Exporter and Blackbox Exporter.
- Grafana dashboards and Prometheus alert rules routed through Alertmanager to a local Mailpit test inbox; optional Grafana SMTP remains separately configurable.
- Uptime Kuma with persistent storage and private internal service connectivity.
- Optional Caddy ingress with automatic HTTPS; Admin path requires Basic Authentication.
- Ansible Ubuntu baseline for Fail2ban, unattended security updates, optional UFW and opt-in SSH hardening.
- PostgreSQL backup and isolated restore-verification scripts with daily/weekly systemd timers, Prometheus textfile metrics and stale/failure alerts.
- Optional Zabbix 8.0 LTS comparison stack in a separate Compose file.
- GitHub Actions CI and a manual SSH deployment workflow.

## Quick start on native Linux

~~~bash
git clone https://github.com/RohanK6136/devops-server-operations-lab.git
cd devops-server-operations-lab
cp .env.example .env
chmod 600 .env
nano .env
docker compose config --quiet
docker compose --profile native-linux up -d --build
./ops/verify-stack.sh
./ops/verify-monitoring.sh
~~~

Set unique strong PostgreSQL and Grafana credentials in .env before starting. Never commit .env or share it in chat. Prometheus alerts are routed to the local Mailpit inbox by default; this is a test receiver, not an external email service.

Default endpoints are loopback-only:
- Main dashboard: http://127.0.0.1:8088/
- Company: http://127.0.0.1:8088/company/
- Shop: http://127.0.0.1:8088/shop/
- Admin sample: http://127.0.0.1:8088/admin/
- Prometheus: http://127.0.0.1:9090/
- Grafana: http://127.0.0.1:3000/
- Uptime Kuma: http://127.0.0.1:3001/
- Alertmanager: http://127.0.0.1:9094/
- Mailpit test inbox: http://127.0.0.1:8026/

## Quick start on Docker Desktop + WSL2

From Ubuntu WSL, start the main project without the native-Linux cAdvisor profile, then launch cAdvisor through Windows PowerShell:

~~~bash
docker compose -f docker-compose.yml -f docker-compose.wsl.yml config --quiet
docker compose -f docker-compose.yml -f docker-compose.wsl.yml up -d --build
PS_SCRIPT=$(wslpath -w "$PWD/ops/start-cadvisor-docker-desktop.ps1")
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$PS_SCRIPT" -ProjectName server-operations-lab
~~~

For the separate V2 project using `.env.v2`, follow [docs/V2-LOCAL-STACK.md](docs/V2-LOCAL-STACK.md).

## Optional isolated V2 profile

For a second local copy that can run alongside the original lab, use the project-scoped V2 Compose profile in [docs/V2-LOCAL-STACK.md](docs/V2-LOCAL-STACK.md). It uses a separate .env.v2 file, loopback port overrides and its own Compose networks/volumes.

On Docker Desktop with WSL2, do not enable the `native-linux` cAdvisor profile. Start the stack from WSL, then run `ops/start-cadvisor-docker-desktop.ps1` from Windows PowerShell (see `docs/V2-LOCAL-STACK.md`).

## Documentation

- docs/FULL-IMPLEMENTATION-GUIDE.md — full local and public deployment sequence.
- docs/V2-LOCAL-STACK.md — isolated V2 Compose profile, ports, WSL filesystem filters and validation.
- docs/DEPLOYMENT-SETUP.md — manual GitHub Actions remote-host deployment prerequisites.
- docs/MONITORING-SETUP.md — Blackbox, Uptime Kuma and alert notifications.
- docs/ANSIBLE-SECURITY-BASELINE.md — safe SSH/firewall hardening sequence.
- docs/DATABASE-BACKUP-RESTORE.md — backup, restore test and timer installation.
- docs/ZABBIX-COMPARISON.md — tools comparison and optional Zabbix test.
- docs/INCIDENT-RUNBOOK.md — incident triage and recovery.
- docs/KUBERNETES-OBSERVABILITY.md — Grafana Cloud Kubernetes metrics/logging evidence.
- docs/IMPLEMENTATION-SIGNOFF.md — demonstration and acceptance checklist.

## Deployment boundaries

- Netlify hosts the public leadership showcase and a read-only live overview Function (public site health, latest GitHub commit and deployment context). It does not run the Ubuntu VM or the Docker/monitoring services; local telemetry remains private on WSL2.
- The private Multipass address 10.97.0.216 is local and cannot be reached from GitHub-hosted runners or arbitrary public clients.
- Public HTTPS requires a separate Linux host with a public IP, a DNS name you control and reachable TCP 80/443. The optional Caddy overlay is not enabled by default.
- Public Admin path is protected by Caddy Basic Authentication. The sample Admin page is static training content, not a real authenticated admin application.
- Grafana, Prometheus, Alertmanager, Mailpit, exporters and Uptime Kuma are loopback-only by default.
- No company production host, external DNS zone, off-host backup destination or live company workload is preconfigured.
- cAdvisor runs privileged with read-only host mounts; review and reduce its access before company production use.

## CI/CD

GitHub Actions validates API tests, shell syntax, Docker Compose configurations, Ansible syntax and Terraform module configuration. The manual deploy workflow requires a reachable Linux Docker host and repository secrets:
- SRE_SERVER_HOST
- SRE_SERVER_USER
- SRE_SERVER_SSH_PRIVATE_KEY
- SRE_SERVER_KNOWN_HOSTS

Optional repository variable: SRE_SERVER_DEPLOY_PATH (restricted to /opt/server-operations-lab or /srv/server-operations-lab).

The existing private Multipass IP is not suitable for GitHub-hosted runner deployment. Use the local deploy script on the VM or configure a separate reachable Linux host.
