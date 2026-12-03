# Publish the leadership showcase to Netlify

## Target

- Public URL: https://devops-operations-demo.netlify.app/
- Netlify site ID: `c0093652-5164-46f2-add9-cea5a1d97b28`
- Static publish directory: `web/`
- Site configuration: root `netlify.toml`

The existing Netlify site was originally created with a manual file upload rather than a Git-connected deployment. The GitHub Actions workflow in `.github/workflows/deploy-netlify.yml` publishes the `web/` directory directly to that existing production site.

## One-time credential setup

1. In Netlify, create a Personal Access Token from the account's user settings / Applications area. Give it a clear name such as `GitHub Actions — devops showcase`.
2. In GitHub, open this repository → **Settings → Secrets and variables → Actions → New repository secret**.
3. Name the secret exactly `NETLIFY_AUTH_TOKEN` and paste the Netlify token into its value field.
4. Save the secret. Never put the token in a file, workflow YAML, issue, or chat message.

The site ID is a public identifier and is already configured in the workflow. The token is the only required secret.

## Publishing

- A push to `main` that changes `web/**` or `netlify.toml` triggers a production publish.
- You can also open **Actions → Publish leadership showcase to Netlify → Run workflow** to publish the current `main` branch.
- The workflow uploads only the static `web/` directory. It does not deploy the Docker Compose stack, change the Kubernetes cluster, or alter Grafana Cloud configuration.
- If `NETLIFY_AUTH_TOKEN` is absent, the workflow safely skips the upload and prints a notice. Add the secret, then rerun the workflow.

## Verify

After a successful run:

1. Open the workflow run and confirm the **Publish production site** step completed.
2. Open https://devops-operations-demo.netlify.app/ in a private/incognito window.
3. Confirm the title reads **Operate with evidence. Recover with confidence.**
4. Test the Grafana dashboard and Loki Explore links. Grafana requires a signed-in session.

The existing published site remains live until Netlify successfully publishes the replacement. A failed publish does not replace the current production deployment.
