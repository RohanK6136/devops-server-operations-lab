# Remote Docker server deployment

This workflow deploys the DevOps Lab to a reachable Ubuntu/Linux Docker host over SSH. It is deliberately manual and requires the explicit confirm_deploy=true input.

## Important: local Multipass is not a GitHub runner target

The current lab VM address (10.97.0.216) is a private Multipass network address. GitHub-hosted runners cannot connect to that private host. Use the local deploy script inside the VM for the existing training environment, or provision a separate Linux host with a reachable SSH endpoint and a stable public IP.

## Prepare the remote host

1. Install Docker Engine and the Docker Compose plugin on a supported Linux distribution.
2. Create the deployment directory: /opt/server-operations-lab (or /srv/server-operations-lab).
3. Ensure the deployment user can run Docker Compose, either through approved sudo configuration or membership in the docker group.
4. Place a protected .env file in that directory. It must contain strong unique POSTGRES_PASSWORD and GRAFANA_ADMIN_PASSWORD values.
5. If public HTTPS is intended, also place .env.public with the actual domain, email and Caddy Admin Basic Auth hash. Keep both files outside Git and restrict permissions (chmod 600).
6. Confirm the domain A/AAAA records point at this server, TCP 80/443 are open, and the Ansible UFW allow list includes the SSH administrator CIDR plus the web ports.

## Configure GitHub repository secrets

Open repository Settings → Secrets and variables → Actions and add:

| Secret | Value |
|---|---|
| SRE_SERVER_HOST | DNS name or public IP of the remote Linux Docker host |
| SRE_SERVER_USER | Dedicated deployment username |
| SRE_SERVER_SSH_PRIVATE_KEY | Private SSH key for that deployment account |
| SRE_SERVER_KNOWN_HOSTS | Host key line obtained and verified through a trusted channel |

Do not use ssh-keyscan output without independently verifying the host fingerprint. Do not paste SSH keys or host credentials into chat.

Optional repository variable:

- SRE_SERVER_DEPLOY_PATH — /opt/server-operations-lab (default) or /srv/server-operations-lab.

## Run a deployment

1. Push the intended code to main.
2. Open GitHub Actions → deploy-server-operations-lab.
3. Click Run workflow.
4. Set confirm_deploy=true and start the workflow.
5. Inspect the SSH/rsync/Compose step output and verify the remote service health.

The workflow preserves server .env, .env.public, .env.zabbix and backups. It synchronizes tracked application/configuration files and runs docker compose config before docker compose up -d --build. It does not delete named volumes or run docker compose down -v.

If .env.public exists on the remote host, the workflow validates and starts the public Caddy profile. If it does not exist, only the local/private Compose stack is started.

## After deployment

On the server, verify:

~~~bash
cd /opt/server-operations-lab
docker compose ps
./ops/verify-stack.sh
docker compose logs --tail=100 web api postgres prometheus grafana
~~~

For a public domain, verify HTTP redirects to HTTPS, the certificate is valid, /admin/ asks for Basic Authentication and monitoring dashboards remain private.

## What this workflow does not do

It does not provision the VM, create DNS records, open cloud security-group ports, configure the user's domain account, generate secrets, create SMTP credentials, configure third-party backup storage or apply Ansible security settings. Prepare and verify those dependencies before running a public deployment.
