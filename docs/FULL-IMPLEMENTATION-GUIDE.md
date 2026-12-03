# DevOps Lab — implementation and deployment guide

This guide covers the DevOps Lab - Multi-site Docker workstream only. It intentionally excludes unrelated project work.

## What is in the repository

- Three independently served Nginx sites: Company, Shop and Admin.
- An Nginx reverse proxy on port 8080, routing /company/, /shop/, /admin/ and /api/.
- PostgreSQL with a persistent named volume, Node.js API health/readiness endpoints and Prometheus metrics.
- Prometheus, Node Exporter, cAdvisor, PostgreSQL Exporter and Blackbox Exporter.
- Grafana with provisioned Server Operations Overview dashboards; optional SMTP settings are available in .env.
- Uptime Kuma with persistent state and access only through localhost by default.
- Optional Caddy public HTTPS ingress; it protects the Admin route with Basic Authentication.
- Ansible host baseline, Terraform read-only Multipass inventory, backup/restore scripts and systemd timers.
- Optional Zabbix 8.0 LTS comparison stack (separate Compose file; not started by default).

## A. Deploy the default stack on the Ubuntu VM

Use the same Ubuntu VM/host that you intend to run the lab on. Do not run docker compose down -v; that removes named data volumes.

~~~bash
git clone https://github.com/RohanK6136/devops-server-operations-lab.git
cd devops-server-operations-lab

cp .env.example .env
chmod 600 .env
nano .env
~~~

Replace both password placeholders with different strong random values. For example, generate values with openssl rand -hex 32, then paste them only into the local .env file. Do not commit or share .env.

Validate and start:

~~~bash
docker compose config --quiet
docker compose up -d --build
docker compose ps
./ops/verify-stack.sh
~~~

Expected local URLs:

- Main operations page: http://127.0.0.1:8088/
- Company: http://127.0.0.1:8088/company/
- Shop: http://127.0.0.1:8088/shop/
- Admin sample: http://127.0.0.1:8088/admin/
- API readiness: http://127.0.0.1:8088/api/health
- Prometheus: http://127.0.0.1:9090/targets
- Grafana: http://127.0.0.1:3000/
- Uptime Kuma: http://127.0.0.1:3001/

Prometheus, Grafana and Uptime Kuma host ports are bound to loopback. Do not open ports 3000, 3001 or 9090 on the public firewall.

For your Windows-host-to-Multipass access pattern, find the VM's current address with `multipass info <instance-name>`, then set `WEB_BIND_IP=<that-private-IPv4>` and `WEB_PORT=8088` in the VM's local `.env`. This binds only the website reverse-proxy port to the VM's private interface, so Windows can open `http://<VM-private-IPv4>:8088/company/`, `/shop/` and `/admin/`. The address is private, not a public production address; do not create public DNS for it.

To keep Grafana, Prometheus and Uptime Kuma private while opening their UIs from Windows, run an SSH tunnel in PowerShell (replace the SSH username and VM address):

~~~powershell
ssh -N -L 3000:127.0.0.1:3000 -L 3001:127.0.0.1:3001 -L 9090:127.0.0.1:9090 <vm-ssh-user>@<vm-private-ip>
~~~

Then open `http://127.0.0.1:3000`, `http://127.0.0.1:3001` and `http://127.0.0.1:9090/targets` on Windows.

## B. Set up actual website availability checks

Open Uptime Kuma locally. Add HTTP monitors with a 60-second interval:

- Company: http://company/health
- Shop: http://shop/health
- Admin: http://admin/health
- Reverse proxy: http://web/health
- API liveness: http://api:3000/health

Uptime Kuma is attached to the private app network, so it can resolve these Docker service names. The Admin sample is static training content, not an authenticated administration system.

Configure an approved notification integration in Uptime Kuma. Send a test notification, stop one site container as a controlled exercise, verify a DOWN notification, start it again and verify recovery. Do not perform this drill on a production service.

Prometheus Blackbox Exporter also probes the local site health endpoints; inspect Prometheus Targets and query probe_success.

## C. Configure alert delivery

Prometheus alert rules are included for missing scrape targets, failed HTTP probes, CPU, memory, filesystem and PostgreSQL exporter connectivity. Grafana SMTP can be enabled by filling the SMTP fields in .env, setting GRAFANA_SMTP_ENABLED=true, then recreating only Grafana:

~~~bash
docker compose up -d --no-deps grafana
~~~

Create a Grafana Contact Point and notification policy using the approved recipient. Use Grafana Alerting's Test action and confirm receipt. No real SMTP password or webhook secret belongs in source control.

The Kubernetes scrape alert and Grafana Cloud contact point described in KUBERNETES-OBSERVABILITY.md are separate from this local Compose stack.

## D. Add public DNS and TLS (optional)

The local Multipass IP 10.97.0.216 is private and cannot be used as a public internet endpoint. For a public deployment, use a Linux host with a stable public IP, a domain name you control and network/firewall access.

1. Create DNS A and, if applicable, AAAA records for the domain pointing to the server public IP.
2. Ensure public TCP ports 80 and 443 reach this host and are not already in use.
3. Copy .env.public.example to .env.public.
4. Set DOMAIN_NAME and ACME_EMAIL.
5. Generate the Admin Basic Auth hash:

~~~bash
docker run --rm caddy:2-alpine caddy hash-password --plaintext 'use-a-unique-password'
~~~

6. Paste the hash into ADMIN_PASSWORD_HASH in .env.public. Double every dollar sign in the saved .env.public file as $$ so Compose passes the original hash value to Caddy.
7. Keep .env.public permission-restricted and out of Git.

Start the public overlay:

~~~bash
docker compose --env-file .env --env-file .env.public -f docker-compose.yml -f docker-compose.public.yml --profile public config --quiet
docker compose --env-file .env --env-file .env.public -f docker-compose.yml -f docker-compose.public.yml --profile public up -d --build
~~~

Caddy terminates TLS and proxies to the internal Nginx web service. It protects /admin/ with Basic Authentication. The public ingress does not publish Grafana, Prometheus, exporters or Uptime Kuma. Caddy can obtain and renew certificates automatically when the real DNS and network prerequisites are met. See the official Caddy HTTPS guide: https://caddyserver.com/docs/automatic-https.

Do not attempt public TLS from the private Multipass address. Use a public server or keep the site local/VPN-only.

## E. Apply Ansible security baseline

See ANSIBLE-SECURITY-BASELINE.md. Start with the default playbook, which installs Fail2ban and unattended updates but leaves UFW and SSH hardening disabled. Only enable UFW after entering the actual admin CIDR and allowing SSH. Only disable SSH password authentication after confirming a second key-authenticated session.

## F. Inventory the Multipass VM with Terraform

See ../infra/terraform-multipass/README.md. The initial Terraform configuration is a read-only data source. It inspects the existing VM and does not create or modify it. The optional resource adoption example requires an import and careful plan review.

## G. Schedule backups and restore tests

The PostgreSQL backup script writes a custom-format dump and SHA-256 sidecar. The restore-test script creates a temporary verification database, restores into it, checks the table count and removes only the temporary database.

~~~bash
./ops/backup-postgres.sh
./ops/restore-test.sh
~~~

Once these scripts have been manually tested on the intended server and the project resides at a stable path, install the systemd timers:

~~~bash
sudo ./ops/install-backup-timers.sh /opt/server-operations-lab
systemctl list-timers --all 'server-operations-lab-*'
~~~

The default schedule is a daily backup at 02:15 UTC and a weekly isolated restore test Sunday at 04:00 UTC. These scripts do not create an off-host backup. Configure an encrypted copy in a separate failure domain before storing important data.

## H. Compare Zabbix

See ZABBIX-COMPARISON.md. The optional Zabbix 8.0 LTS Compose stack is separate and only for comparison. Run one monitoring stack at a time on the 6-GB VM, use the same target workload and record CPU, memory, disk, detection latency and administration effort. Do not claim performance wins without measurements.

## I. Deploy to a remote Linux server via GitHub Actions

The repository contains a manual deploy workflow. It requires the server to be reachable by the GitHub runner over SSH. The private Multipass address 10.97.0.216 is not reachable from GitHub-hosted runners.

Configure these GitHub repository secrets only when you have a separate reachable server:
- SRE_SERVER_HOST
- SRE_SERVER_USER
- SRE_SERVER_SSH_PRIVATE_KEY
- SRE_SERVER_KNOWN_HOSTS (pre-verified host key; never trust an unverified scan)

Optional repository variable:
- SRE_SERVER_DEPLOY_PATH=/opt/server-operations-lab

Prepare the server directory, protected .env and any .env.public file first. Then run Actions → deploy-server-operations-lab → Run workflow and explicitly set confirm_deploy=true. See DEPLOYMENT-SETUP.md. Never paste SSH private keys or deployment credentials into chat or commit them.

## Important deployment boundaries

- Netlify hosts the static presentation website only. It does not run this Ubuntu VM or the Docker Compose monitoring services.
- The current local VM remains host-only while it has a private Multipass IP.
- The sample Admin site is not an actual secured admin product; public access is protected at Caddy ingress, but use a real application authentication system for production.
- cAdvisor is privileged and mounts host paths. Review its access and reduce privileges/host mounts before using this stack on a company production server.
- No company production server or real customer workload is configured by this repository.
