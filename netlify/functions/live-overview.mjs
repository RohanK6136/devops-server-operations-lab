const REPOSITORY = "RohanK6136/devops-server-operations-lab";
const GITHUB_COMMITS_URL = "https://api.github.com/repos/" + REPOSITORY + "/commits?per_page=1";
const SHOWCASE_URL = "https://devops-operations-demo.netlify.app/";

async function fetchWithTimeout(url, options = {}, timeoutMs = 5000) {
  const controller = new AbortController();
  const timeout = setTimeout(() => controller.abort(), timeoutMs);
  try {
    return await fetch(url, { ...options, signal: controller.signal });
  } finally {
    clearTimeout(timeout);
  }
}

function json(data, status = 200) {
  return new Response(JSON.stringify(data), {
    status,
    headers: {
      "Content-Type": "application/json; charset=utf-8",
      "Cache-Control": "public, max-age=10, s-maxage=30, stale-while-revalidate=60",
      "X-Content-Type-Options": "nosniff"
    }
  });
}

export default async (request, context) => {
  if (request.method !== "GET") {
    return json({ error: "Method not allowed" }, 405);
  }

  const checkedAt = new Date().toISOString();
  const startedAt = Date.now();

  const [siteResult, githubResult] = await Promise.allSettled([
    (async () => {
      const before = Date.now();
      const response = await fetchWithTimeout(SHOWCASE_URL, {
        method: "GET",
        redirect: "follow",
        headers: { "User-Agent": "DevOps-Operations-Showcase/1.0" }
      });
      return {
        status: response.ok ? "up" : "degraded",
        httpStatus: response.status,
        latencyMs: Date.now() - before,
        url: SHOWCASE_URL
      };
    })(),
    (async () => {
      const response = await fetchWithTimeout(GITHUB_COMMITS_URL, {
        headers: {
          "Accept": "application/vnd.github+json",
          "X-GitHub-Api-Version": "2022-11-28",
          "User-Agent": "DevOps-Operations-Showcase/1.0"
        }
      });
      const remaining = response.headers.get("x-ratelimit-remaining");
      if (!response.ok) {
        return {
          status: "unavailable",
          httpStatus: response.status,
          rateLimitRemaining: remaining,
          message: response.status === 403
            ? "GitHub API rate limit or access restriction"
            : "GitHub returned an unsuccessful response"
        };
      }
      const commits = await response.json();
      const latest = Array.isArray(commits) ? commits[0] : null;
      if (!latest) {
        return { status: "empty", message: "No commit was returned by GitHub" };
      }
      return {
        status: "up",
        repository: REPOSITORY,
        url: "https://github.com/" + REPOSITORY,
        sha: latest.sha || null,
        shortSha: latest.sha ? latest.sha.slice(0, 7) : null,
        message: latest.commit?.message?.split("\n")[0] || "Commit message unavailable",
        author: latest.commit?.author?.name || latest.author?.login || "Unknown",
        committedAt: latest.commit?.author?.date || latest.commit?.committer?.date || null,
        commitUrl: latest.html_url || null,
        rateLimitRemaining: remaining
      };
    })()
  ]);

  const site = siteResult.status === "fulfilled"
    ? siteResult.value
    : {
        status: "down",
        httpStatus: null,
        latencyMs: null,
        url: SHOWCASE_URL,
        message: siteResult.reason?.name === "AbortError" ? "Request timed out" : "Could not reach the public showcase"
      };

  const github = githubResult.status === "fulfilled"
    ? githubResult.value
    : {
        status: "unavailable",
        message: githubResult.reason?.name === "AbortError" ? "GitHub request timed out" : "Could not retrieve the latest commit"
      };

  const deploy = context?.deploy || {};
  const siteContext = context?.site || {};

  return json({
    checkedAt,
    functionLatencyMs: Date.now() - startedAt,
    site,
    github,
    deployment: {
      siteName: siteContext.name || "devops-operations-demo",
      siteId: siteContext.id || null,
      deployId: deploy.id || null,
      context: deploy.context || null,
      branch: deploy.branch || null,
      deployUrl: deploy.deploy_url || deploy.url || null,
      publishedAt: deploy.published_at || deploy.created_at || null
    },
    localMonitoring: {
      status: "local-only",
      connected: false,
      message: "Prometheus, Grafana, Alertmanager, Uptime Kuma and Docker run on the WSL2 machine and are not connected to this public Netlify site. No local metrics are exposed or simulated."
    }
  });
};
