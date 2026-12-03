# Server Operations & SRE Lab

A free/open-source starter lab for application observability, uptime checks, infrastructure metrics, PostgreSQL backups and restore verification, and operational runbooks.

## Leadership demo

The static showcase is published at **https://devops-operations-demo.netlify.app/**.

It provides a guided walkthrough of the Docker Compose service lab, the Docker Desktop Kubernetes monitoring work, Grafana Cloud metrics and Loki logs, alerting validation, and the current operational investigation. The page is a presentation layer; live telemetry remains inside the authenticated Grafana Cloud stack.

- [Presenter walkthrough](docs/LEADERSHIP-DEMO.md)
- [Kubernetes metrics and centralized logging notes](docs/KUBERNETES-OBSERVABILITY.md)
- [Netlify publishing setup](docs/NETLIFY-DEPLOYMENT.md)
- [Local monitoring setup](docs/MONITORING-SETUP.md)
- [Incident runbook](docs/INCIDENT-RUNBOOK.md)

## Scope

This repository is a standalone learning and proof-of-concept lab. It is not deployed to the company server and must be reviewed against actual host capacity, network policy, and backup retention requirements before production use.

## Quick start

1. Copy `.env.example` to `.env` and replace all example credentials with strong local secrets.
2. Review `docker-compose.yml`, firewall requirements, volume mounts and exposed ports.
3. Start the lab with `docker compose up -d --build`.
4. Open the web dashboard and monitoring services only from trusted networks; do not expose Prometheus, Grafana or exporters publicly without authentication and network controls.
5. Read `docs/MONITORING-SETUP.md` and `docs/DATABASE-BACKUP-RESTORE.md` before using backup scripts.

## Validation

Run API tests with `cd api && npm test`. Shell scripts can be syntax-checked using `bash -n ops/*.sh`.

## Important

No company credentials, production data, or real customer information belong in this repository. Use a private production configuration and a separate secret manager for deployment.
