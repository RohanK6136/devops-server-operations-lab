# Dynamic Netlify operations showcase

The Netlify site publishes the existing leadership presentation from \`web/\` and adds a read-only Netlify Function at \`/api/overview\`.

## Live data

- Public showcase: an HTTP GET health check of the exact public Netlify showcase URL, including response code and measured latency.
- GitHub: latest commit metadata for \`RohanK6136/devops-server-operations-lab\` through the public GitHub REST API.
- Netlify: deployment/site context supplied by the running Function context, when those fields are available.
- Local monitoring: explicitly displayed as local-only. The Function does not probe localhost, private IPs, the WSL2 machine, or the temporary Cloudflare tunnel.

The dashboard refreshes every 30 seconds and includes a manual refresh control. The Function applies a short response cache and uses bounded outbound request timeouts.

## Deploy

The Netlify build is configured with the repository root as base, \`web\` as the publish directory, and \`netlify/functions\` as the Functions directory. The rewrite \`/api/overview\` maps to the \`live-overview\` Function.

After pushing the feature branch, inspect the Netlify Deploy Preview and test:

\`\`\`bash
curl -i https://DEPLOY-PREVIEW-URL/api/overview
\`\`\`

A successful response includes \`site\`, \`github\`, \`deployment\`, and \`localMonitoring\` fields.

## Important boundary

Netlify hosts this public presentation and its serverless overview endpoint. It does **not** host the user's Docker Compose, Kubernetes, Prometheus, Grafana, Alertmanager, Mailpit or Uptime Kuma processes. Those processes remain on the local WSL2/Docker Desktop environment and are not internet-accessible. A future telemetry integration must use a separately reachable, authenticated HTTPS endpoint with credentials stored server-side as Netlify environment variables. Never expose Grafana or Prometheus credentials in browser JavaScript.
