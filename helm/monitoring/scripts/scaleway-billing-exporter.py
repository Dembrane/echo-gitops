"""
Lightweight Prometheus exporter for Scaleway billing/v2beta1/consumptions.

Polls GET https://api.scaleway.com/billing/v2beta1/consumptions for the current
UTC month (YYYY-MM) every REFRESH_SECONDS (default 900s) and serves Prometheus
metrics on :9401/metrics. Stdlib only — zero external dependencies.

Requires secret scaleway-billing-credentials with keys:
  - SCW_SECRET_KEY (read-only billing IAM key)
  - SCW_ORGANIZATION_ID
"""
import datetime
import http.server
import json
import os
import threading
import time
import urllib.parse
import urllib.request

API_BASE = "https://api.scaleway.com/billing/v2beta1/consumptions"
PORT = int(os.environ.get("PORT", "9401"))
REFRESH_SECONDS = int(os.environ.get("REFRESH_SECONDS", "900"))
SECRET_KEY = os.environ.get("SCW_SECRET_KEY", "").strip()
ORG_ID = os.environ.get("SCW_ORGANIZATION_ID", "").strip()

_lock = threading.Lock()
_state = {
    "metrics_text": "# scaleway billing exporter starting\nscaleway_billing_last_scrape_success 0\n",
}


def _esc(val: str) -> str:
    return (val or "").replace("\\", "\\\\").replace('"', '\\"').replace("\n", " ")


def _money_to_float(value: dict) -> float:
    if not isinstance(value, dict):
        return 0.0
    units = float(value.get("units", 0) or 0)
    nanos = float(value.get("nanos", 0) or 0)
    return units + nanos / 1e9


def fetch_consumptions():
    period = datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m")
    rows = []
    page = 1
    while True:
        qs = urllib.parse.urlencode(
            {
                "organization_id": ORG_ID,
                "billing_period": period,
                "page": page,
                "page_size": 100,
            }
        )
        req = urllib.request.Request(
            f"{API_BASE}?{qs}",
            headers={"X-Auth-Token": SECRET_KEY, "Accept": "application/json"},
        )
        with urllib.request.urlopen(req, timeout=20) as resp:
            data = json.loads(resp.read().decode("utf-8"))
        batch = data.get("consumptions") or []
        rows.extend(batch)
        total = int(data.get("total_count", len(rows)) or len(rows))
        if not batch or len(rows) >= total:
            break
        page += 1
    return period, rows


def render_metrics() -> str:
    lines = [
        "# HELP scaleway_billing_consumption_eur Scaleway month-to-date consumption in EUR from billing/v2beta1/consumptions.",
        "# TYPE scaleway_billing_consumption_eur gauge",
    ]
    now = time.time()
    if not SECRET_KEY or not ORG_ID:
        lines.append("# scaleway-billing-credentials missing SCW_SECRET_KEY or SCW_ORGANIZATION_ID")
        lines.append("scaleway_billing_last_scrape_success 0")
        lines.append(f"scaleway_billing_last_scrape_timestamp_seconds {now:.0f}")
        return "\n".join(lines) + "\n"

    try:
        period, rows = fetch_consumptions()
        agg = {}
        for item in rows:
            category = item.get("category_name") or "unknown"
            product = item.get("product_name") or "unknown"
            project = item.get("project_id") or "org"
            eur = _money_to_float(item.get("value"))
            key = (category, product, project, period)
            agg[key] = agg.get(key, 0.0) + eur
        for (category, product, project, per), eur in sorted(agg.items()):
            lines.append(
                f'scaleway_billing_consumption_eur{{category_name="{_esc(category)}",'
                f'product_name="{_esc(product)}",'
                f'project_id="{_esc(project)}",'
                f'billing_period="{_esc(per)}"}} {eur:.6f}'
            )
        lines.append("# HELP scaleway_billing_last_scrape_success 1 if the last Scaleway billing API poll succeeded.")
        lines.append("# TYPE scaleway_billing_last_scrape_success gauge")
        lines.append("scaleway_billing_last_scrape_success 1")
    except Exception as exc:
        lines.append(f"# scrape error: {_esc(str(exc))}")
        lines.append("scaleway_billing_last_scrape_success 0")

    lines.append("# HELP scaleway_billing_last_scrape_timestamp_seconds Unix timestamp of the last Scaleway billing poll.")
    lines.append("# TYPE scaleway_billing_last_scrape_timestamp_seconds gauge")
    lines.append(f"scaleway_billing_last_scrape_timestamp_seconds {now:.0f}")
    return "\n".join(lines) + "\n"


def poll_loop() -> None:
    while True:
        text = render_metrics()
        with _lock:
            _state["metrics_text"] = text
        time.sleep(REFRESH_SECONDS)


class Handler(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path == "/healthz":
            self.send_response(200)
            self.end_headers()
            self.wfile.write(b"ok\n")
            return
        if self.path == "/metrics":
            with _lock:
                body = _state["metrics_text"].encode("utf-8")
            self.send_response(200)
            self.send_header("Content-Type", "text/plain; version=0.0.4; charset=utf-8")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)
            return
        self.send_response(404)
        self.end_headers()

    def log_message(self, fmt, *args):
        return


if __name__ == "__main__":
    t = threading.Thread(target=poll_loop, daemon=True)
    t.start()
    http.server.ThreadingHTTPServer(("0.0.0.0", PORT), Handler).serve_forever()
