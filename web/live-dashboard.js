(() => {
  const escapeHtml = (value) => String(value ?? "").replace(/[&<>"']/g, (char) => ({
    "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;"
  })[char]);

  const style = document.createElement("style");
  style.textContent = [
    ".live-section{padding:0 0 62px;scroll-margin-top:88px}",
    ".live-head{display:flex;justify-content:space-between;align-items:end;gap:18px;margin-bottom:17px}",
    ".live-head h2{font-size:clamp(24px,3vw,34px);letter-spacing:-.04em;margin:5px 0 0}",
    ".live-head p{font-size:12px;color:var(--muted);max-width:620px;margin:6px 0 0}",
    ".live-controls{display:flex;align-items:center;gap:9px;flex-wrap:wrap}",
    ".live-refresh{border:1px solid #3e5874;background:#18304a;color:var(--text);padding:9px 12px;border-radius:9px;font:inherit;font-size:11px;font-weight:800;cursor:pointer}",
    ".live-refresh:disabled{opacity:.55;cursor:wait}",
    ".live-grid{display:grid;grid-template-columns:repeat(4,minmax(0,1fr));gap:12px}",
    ".live-card{background:linear-gradient(150deg,#14243a,#0f1a2b);border:1px solid var(--line);border-radius:var(--radius);padding:17px;min-width:0}",
    ".live-card h3{font-size:12px;margin:0 0 10px;color:var(--muted);font-weight:800;letter-spacing:.04em;text-transform:uppercase}",
    ".live-value{font-size:20px;font-weight:900;letter-spacing:-.03em;overflow-wrap:anywhere}",
    ".live-sub{font-size:10px;color:var(--soft);margin-top:7px;overflow-wrap:anywhere}",
    ".live-badge{display:inline-flex;align-items:center;gap:6px;border-radius:99px;padding:4px 8px;font-size:9px;font-weight:900;letter-spacing:.07em;text-transform:uppercase;border:1px solid #35695d;background:#102d2a;color:var(--mint)}",
    ".live-badge[data-state='degraded'],.live-badge[data-state='unavailable'],.live-badge[data-state='down']{border-color:#755c37;background:#2d2618;color:var(--amber)}",
    ".live-badge[data-state='local-only']{border-color:#53647a;background:#1b2a3c;color:#c3d1e2}",
    ".live-detail{font-size:11px;color:#c7d6e8;margin-top:9px;line-height:1.5;overflow-wrap:anywhere}",
    ".live-detail a{color:var(--blue);text-decoration:none}",
    ".live-meta{font-size:10px;color:var(--soft);margin-top:9px}",
    ".live-foot{display:flex;justify-content:space-between;gap:12px;align-items:center;margin-top:12px;color:var(--soft);font-size:10px;flex-wrap:wrap}",
    ".live-note{padding:13px 15px;border:1px solid var(--line);border-radius:12px;background:#0d1a2a;color:var(--muted);font-size:11px;margin-top:12px}",
    "@media(max-width:900px){.live-grid{grid-template-columns:repeat(2,minmax(0,1fr))}}",
    "@media(max-width:620px){.live-head{display:block}.live-controls{margin-top:12px}.live-grid{grid-template-columns:1fr}}"
  ].join("");
  document.head.appendChild(style);

  const section = document.createElement("section");
  section.className = "live-section";
  section.id = "live-ops";
  section.innerHTML = [
    '<div class="live-head">',
      '<div><div class="eyebrow">Live data · serverless overview</div>',
      '<h2>Current operations snapshot</h2>',
      '<p>Live public website check, latest GitHub commit and Netlify deployment context. The local WSL2 monitoring stack is shown separately and is not remotely connected.</p></div>',
      '<div class="live-controls"><span class="live-badge" id="liveApiState" data-state="loading">Connecting</span>',
      '<button class="live-refresh" id="liveRefresh" type="button">↻ Refresh now</button></div>',
    '</div>',
    '<div class="live-grid" id="liveGrid" aria-live="polite">',
      '<article class="live-card"><h3>Public showcase</h3><div class="live-value">Checking…</div></article>',
      '<article class="live-card"><h3>Latest GitHub commit</h3><div class="live-value">Loading…</div></article>',
      '<article class="live-card"><h3>Netlify deployment</h3><div class="live-value">Loading…</div></article>',
      '<article class="live-card"><h3>Local monitoring</h3><div class="live-value">Local only</div></article>',
    '</div>',
    '<div class="live-foot"><span id="liveCheckedAt">Waiting for first check…</span><span>Auto-refresh every 30 seconds</span></div>',
    '<div class="live-note">This panel uses a Netlify Function to retrieve public data. It does not pretend that local Prometheus or Grafana metrics are available on the internet. To display those metrics later, configure a separately secured remote endpoint.</div>'
  ].join("");

  const hero = document.querySelector("main .hero");
  if (hero) hero.insertAdjacentElement("afterend", section);
  const grid = section.querySelector("#liveGrid");
  const badge = section.querySelector("#liveApiState");
  const button = section.querySelector("#liveRefresh");
  const checkedAt = section.querySelector("#liveCheckedAt");
  let inFlight = false;

  const label = (state) => ({
    up: "Operational", degraded: "Degraded", down: "Unreachable",
    unavailable: "Unavailable", empty: "No data", "local-only": "Local only"
  }[state] || "Checking");

  function card(title, state, value, detail, meta) {
    return '<article class="live-card"><h3>' + escapeHtml(title) + '</h3>' +
      '<span class="live-badge" data-state="' + escapeHtml(state) + '">' + escapeHtml(label(state)) + '</span>' +
      '<div class="live-value" style="margin-top:10px">' + escapeHtml(value) + '</div>' +
      '<div class="live-detail">' + (detail || "") + '</div>' +
      '<div class="live-meta">' + escapeHtml(meta || "") + '</div></article>';
  }

  async function refresh() {
    if (inFlight) return;
    inFlight = true;
    button.disabled = true;
    button.textContent = "Refreshing…";
    badge.dataset.state = "loading";
    badge.textContent = "Refreshing";
    try {
      const response = await fetch("/api/overview", { cache: "no-store", headers: { "Accept": "application/json" } });
      if (!response.ok) throw new Error("Overview API returned HTTP " + response.status);
      const data = await response.json();
      const site = data.site || {};
      const github = data.github || {};
      const deploy = data.deployment || {};
      const local = data.localMonitoring || {};
      const commitDetail = github.commitUrl
        ? '<a href="' + escapeHtml(github.commitUrl) + '" target="_blank" rel="noopener noreferrer">' + escapeHtml(github.message || "View latest commit") + ' ↗</a>'
        : escapeHtml(github.message || "Latest commit could not be retrieved.");
      const deployDetail = deploy.deployUrl
        ? '<a href="' + escapeHtml(deploy.deployUrl) + '" target="_blank" rel="noopener noreferrer">Open this deployment ↗</a>'
        : "Deployment metadata is supplied by the running Netlify Function context.";
      const siteValue = site.httpStatus ? "HTTP " + site.httpStatus : "No response";
      const siteMeta = site.latencyMs !== null && site.latencyMs !== undefined ? site.latencyMs + " ms response time" : (site.message || "");
      const commitMeta = github.committedAt ? "Committed " + new Date(github.committedAt).toLocaleString() : "Commit date unavailable";
      const deployValue = deploy.deployId ? String(deploy.deployId).slice(0, 12) : "Context unavailable";
      const deployMeta = [deploy.context, deploy.branch, deploy.siteName].filter(Boolean).join(" · ") || "Netlify site context";
      const localValue = "Not remotely connected";
      grid.innerHTML = [
        card("Public showcase", site.status || "unavailable", siteValue, escapeHtml(site.url || "https://devops-operations-demo.netlify.app/"), siteMeta),
        card("Latest GitHub commit", github.status || "unavailable", github.shortSha || "No SHA", commitDetail, commitMeta),
        card("Netlify deployment", deploy.deployId ? "up" : "unavailable", deployValue, deployDetail, deployMeta),
        card("Local monitoring", "local-only", localValue, escapeHtml(local.message || "Local WSL2 monitoring is not connected."), "Prometheus · Grafana · Uptime Kuma · Docker")
      ].join("");
      badge.dataset.state = site.status === "up" && github.status === "up" ? "up" : "degraded";
      badge.textContent = site.status === "up" && github.status === "up" ? "Live data loaded" : "Partial data";
      checkedAt.textContent = "Last checked: " + new Date(data.checkedAt || Date.now()).toLocaleString() +
        " · Function response: " + (data.functionLatencyMs ?? "—") + " ms";
    } catch (error) {
      badge.dataset.state = "down";
      badge.textContent = "API unavailable";
      checkedAt.textContent = "Last check failed: " + (error?.message || "Unknown error");
      grid.innerHTML = card("Live dashboard API", "down", "Unavailable", "The live overview could not be loaded. The rest of the project presentation is still available below.", "Check the Netlify Function deployment and logs.");
    } finally {
      inFlight = false;
      button.disabled = false;
      button.textContent = "↻ Refresh now";
    }
  }

  button.addEventListener("click", refresh);
  refresh();
  window.setInterval(refresh, 30000);
})();