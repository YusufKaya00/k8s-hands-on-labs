import json
import logging
import math
import os
import random
import socket
import time
from flask import Flask, jsonify, render_template_string, request

app = Flask(__name__)

logging.basicConfig(
    level=logging.INFO,
    format='{"time":"%(asctime)s","level":"%(levelname)s","service":"demo-web","pod":"'
    + socket.gethostname()
    + '","msg":"%(message)s"}',
)
logger = logging.getLogger("demo-web")

APP_VERSION = os.getenv("APP_VERSION", "2.0.0-ui")
NR_APP_NAME = os.getenv("NEW_RELIC_APP_NAME", "demo-web-azure-rke2")
NR_APM_ENABLED = bool(os.getenv("NEW_RELIC_LICENSE_KEY", "").strip())

ITEMS = [
    {"id": 1, "name": "Azure RKE2 Cluster", "status": "active"},
    {"id": 2, "name": "Rancher Management UI", "status": "active"},
    {"id": 3, "name": "New Relic Observability", "status": "monitoring"},
    {"id": 4, "name": "Argo CD GitOps", "status": "synced"},
]

HTML_TEMPLATE = """<!DOCTYPE html>
<html lang="tr">
<head>
  <meta charset="UTF-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0" />
  <title>demo-web | New Relic Observability Test Paneli</title>
  <style>
    :root {
      --bg: #0f172a;
      --card: #1e293b;
      --border: #334155;
      --text: #f8fafc;
      --muted: #94a3b8;
      --green: #10b981;
      --yellow: #f59e0b;
      --red: #ef4444;
      --blue: #3b82f6;
      --purple: #8b5cf6;
    }
    * { box-sizing: border-box; margin: 0; padding: 0; }
    body {
      font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif;
      background: var(--bg);
      color: var(--text);
      padding: 24px;
      line-height: 1.5;
    }
    .container { max-width: 1050px; margin: 0 auto; }
    header {
      display: flex; flex-wrap: wrap; justify-content: space-between; align-items: center;
      gap: 12px; padding-bottom: 18px; border-bottom: 1px solid var(--border); margin-bottom: 20px;
    }
    h1 { font-size: 1.45rem; font-weight: 700; }
    .subtitle { color: var(--muted); font-size: 0.9rem; }
    .badges { display: flex; flex-wrap: wrap; gap: 8px; }
    .badge {
      background: var(--card); border: 1px solid var(--border); border-radius: 999px;
      padding: 5px 12px; font-size: 0.8rem; color: var(--muted);
    }
    .badge strong { color: var(--text); }
    .badge.ok { border-color: var(--green); color: var(--green); }
    .badge.warn { border-color: var(--yellow); color: var(--yellow); }

    .grid {
      display: grid; grid-template-columns: repeat(auto-fit, minmax(300px, 1fr));
      gap: 16px; margin-bottom: 20px;
    }
    .card {
      background: var(--card); border: 1px solid var(--border); border-radius: 12px; padding: 18px;
    }
    .card h2 { font-size: 1.05rem; margin-bottom: 6px; }
    .card p { font-size: 0.85rem; color: var(--muted); margin-bottom: 14px; }

    .btn-group { display: flex; flex-wrap: wrap; gap: 8px; }
    button {
      border: none; border-radius: 8px; padding: 9px 14px; font-size: 0.85rem; font-weight: 600;
      cursor: pointer; color: #fff; transition: opacity 0.15s, transform 0.1s;
    }
    button:hover { opacity: 0.9; }
    button:active { transform: scale(0.98); }
    button:disabled { opacity: 0.5; cursor: not-allowed; }

    .btn-blue { background: var(--blue); }
    .btn-green { background: var(--green); }
    .btn-yellow { background: var(--yellow); color: #0f172a; }
    .btn-red { background: var(--red); }
    .btn-purple { background: var(--purple); }
    .btn-ghost { background: transparent; border: 1px solid var(--border); color: var(--muted); }

    .form-row { display: flex; gap: 8px; flex-wrap: wrap; margin-bottom: 10px; }
    select, input {
      background: #0f172a; border: 1px solid var(--border); color: var(--text);
      border-radius: 8px; padding: 8px 10px; font-size: 0.85rem;
    }
    input { flex: 1; min-width: 160px; }

    .stats {
      display: grid; grid-template-columns: repeat(auto-fit, minmax(140px, 1fr));
      gap: 12px; margin-bottom: 20px;
    }
    .stat {
      background: var(--card); border: 1px solid var(--border); border-radius: 10px; padding: 12px 14px;
    }
    .stat-label { font-size: 0.75rem; color: var(--muted); text-transform: uppercase; }
    .stat-val { font-size: 1.35rem; font-weight: 700; margin-top: 2px; }

    .console-header {
      display: flex; justify-content: space-between; align-items: center; margin-bottom: 10px;
    }
    .log-list {
      background: #020617; border: 1px solid var(--border); border-radius: 10px;
      padding: 12px; max-height: 320px; overflow-y: auto; font-family: ui-monospace, SFMono-Regular, monospace;
      font-size: 0.82rem;
    }
    .log-item {
      padding: 8px 10px; border-bottom: 1px solid #1e293b; display: flex; flex-direction: column; gap: 4px;
    }
    .log-item:last-child { border-bottom: none; }
    .log-top { display: flex; justify-content: space-between; gap: 8px; flex-wrap: wrap; }
    .code-2xx { color: var(--green); font-weight: 700; }
    .code-5xx { color: var(--red); font-weight: 700; }
    .payload { color: #cbd5e1; white-space: pre-wrap; word-break: break-all; font-size: 0.78rem; }
  </style>
</head>
<body>
  <div class="container">
    <header>
      <div>
        <h1>demo-web Observability Paneli</h1>
        <div class="subtitle">Azure RKE2 + Rancher + Argo CD + New Relic Test Arayüzü</div>
      </div>
      <div class="badges">
        <span class="badge">Pod: <strong>{{ pod }}</strong></span>
        <span class="badge">Sürüm: <strong>{{ version }}</strong></span>
        <span class="badge {{ 'ok' if nr_enabled else 'warn' }}">
          New Relic APM: <strong>{{ 'Aktif' if nr_enabled else 'Sadece Infra/Logs' }}</strong>
        </span>
      </div>
    </header>

    <section class="stats">
      <div class="stat"><div class="stat-label">Toplam İstek</div><div class="stat-val" id="st-total">0</div></div>
      <div class="stat"><div class="stat-label">Başarılı (2xx)</div><div class="stat-val" id="st-ok" style="color:var(--green)">0</div></div>
      <div class="stat"><div class="stat-label">Hata (5xx)</div><div class="stat-val" id="st-err" style="color:var(--red)">0</div></div>
      <div class="stat"><div class="stat-label">Son Gecikme</div><div class="stat-val" id="st-lat">-</div></div>
    </section>

    <div class="grid">
      <div class="card">
        <h2>1. Temel APM &amp; Latency Testleri</h2>
        <p>New Relic APM transaction süresi, throughput ve error rate grafiklerini tetikler.</p>
        <div class="btn-group">
          <button class="btn-green" onclick="callApi('/api/items')">Normal İstek (/api/items)</button>
          <button class="btn-yellow" onclick="callApi('/api/slow')">Yavaş İstek (/api/slow)</button>
          <button class="btn-red" onclick="callApi('/api/error')">500 Hatası (/api/error)</button>
          <button class="btn-blue" onclick="callApi('/healthz')">Healthz</button>
        </div>
      </div>

      <div class="card">
        <h2>2. Yük &amp; CPU Simülasyonu</h2>
        <p>New Relic Kubernetes CPU grafiği ve trafik dalgası üretmek için kullan.</p>
        <div class="btn-group">
          <button class="btn-purple" onclick="callApi('/api/cpu?ms=1200')">CPU Spike (1.2s)</button>
          <button class="btn-blue" id="burst-btn" onclick="runBurst()">10 Karışık İstek At</button>
        </div>
      </div>

      <div class="card">
        <h2>3. Özel Log Testi (New Relic Logs)</h2>
        <p>Seçtiğin seviyede JSON log basar; New Relic Logs ekranında mesajla arayabilirsin.</p>
        <div class="form-row">
          <select id="log-level">
            <option value="INFO">INFO</option>
            <option value="WARNING">WARNING</option>
            <option value="ERROR">ERROR</option>
          </select>
          <input id="log-msg" type="text" value="New Relic panel test kaydi" placeholder="Log mesajı..." />
        </div>
        <button class="btn-blue" onclick="sendCustomLog()">Log Gönder</button>
      </div>
    </div>

    <div class="card">
      <div class="console-header">
        <h2>Canlı İstek Çıktıları</h2>
        <button class="btn-ghost" onclick="clearLogs()">Temizle</button>
      </div>
      <div class="log-list" id="log-list">
        <div class="log-item" style="color:var(--muted)">Henüz istek atılmadı. Yukarıdaki butonlardan birine bas.</div>
      </div>
    </div>
  </div>

  <script>
    const stats = { total: 0, ok: 0, err: 0 };
    let firstLog = true;

    function updateStats(ok, ms) {
      stats.total += 1;
      if (ok) stats.ok += 1; else stats.err += 1;
      document.getElementById("st-total").textContent = stats.total;
      document.getElementById("st-ok").textContent = stats.ok;
      document.getElementById("st-err").textContent = stats.err;
      document.getElementById("st-lat").textContent = ms + " ms";
    }

    function appendLog(method, url, status, ms, body) {
      const list = document.getElementById("log-list");
      if (firstLog) { list.innerHTML = ""; firstLog = false; }
      const item = document.createElement("div");
      item.className = "log-item";
      const cls = status >= 200 && status < 400 ? "code-2xx" : "code-5xx";
      const now = new Date().toLocaleTimeString();
      item.innerHTML = `
        <div class="log-top">
          <span><strong>${method}</strong> ${url}</span>
          <span><span class="${cls}">HTTP ${status}</span> · ${ms} ms · ${now}</span>
        </div>
        <div class="payload">${body.slice(0, 350)}</div>
      `;
      list.prepend(item);
    }

    async function callApi(url, options = {}) {
      const t0 = performance.now();
      const method = options.method || "GET";
      try {
        const res = await fetch(url, options);
        const text = await res.text();
        const ms = Math.round(performance.now() - t0);
        updateStats(res.ok, ms);
        appendLog(method, url, res.status, ms, text);
      } catch (e) {
        const ms = Math.round(performance.now() - t0);
        updateStats(false, ms);
        appendLog(method, url, 0, ms, String(e));
      }
    }

    async function sendCustomLog() {
      const level = document.getElementById("log-level").value;
      const message = document.getElementById("log-msg").value || "Bos test mesaji";
      await callApi("/api/log", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ level, message })
      });
    }

    async function runBurst() {
      const btn = document.getElementById("burst-btn");
      btn.disabled = true;
      btn.textContent = "Gönderiliyor...";
      const endpoints = [
        "/api/items", "/api/items", "/api/items",
        "/api/slow", "/api/slow",
        "/api/error", "/api/error",
        "/api/cpu?ms=400",
        "/api/items", "/healthz"
      ];
      await Promise.all(endpoints.map((ep) => callApi(ep)));
      btn.disabled = false;
      btn.textContent = "10 Karışık İstek At";
    }

    function clearLogs() {
      document.getElementById("log-list").innerHTML =
        '<div class="log-item" style="color:var(--muted)">Log listesi temizlendi.</div>';
      firstLog = true;
    }
  </script>
</body>
</html>
"""


@app.route("/")
def index():
    # Tarayicidan geliyorsa HTML paneli, curl/API istemcisinden geliyorsa JSON don
    if "text/html" in request.headers.get("Accept", ""):
        logger.info("Web arayuzu acildi")
        return render_template_string(
            HTML_TEMPLATE,
            pod=socket.gethostname(),
            version=APP_VERSION,
            nr_enabled=NR_APM_ENABLED,
        )
    logger.info("Ana sayfa JSON istegi alindi")
    return jsonify(
        {
            "app": "demo-web",
            "version": APP_VERSION,
            "pod": socket.gethostname(),
            "newrelic_app": NR_APP_NAME,
            "newrelic_apm_enabled": NR_APM_ENABLED,
            "endpoints": ["/healthz", "/api/items", "/api/slow", "/api/error", "/api/cpu", "/api/log"],
        }
    )


@app.route("/healthz")
def healthz():
    return jsonify({"status": "ok", "pod": socket.gethostname()}), 200


@app.route("/api/items")
def get_items():
    logger.info("Items listelendi")
    return jsonify({"count": len(ITEMS), "pod": socket.gethostname(), "items": ITEMS}), 200


@app.route("/api/slow")
def slow_endpoint():
    """New Relic APM'de yavas transaction / latency grafigi gormek icin."""
    delay = round(random.uniform(1.2, 2.8), 2)
    logger.warning(f"Yavas istek simule ediliyor: {delay}s")
    time.sleep(delay)
    return jsonify({"status": "slow-ok", "pod": socket.gethostname(), "delay_seconds": delay}), 200


@app.route("/api/error")
def error_endpoint():
    """New Relic APM'de Error Rate ve Logs icinde ERROR kaydi gormek icin."""
    logger.error("Simule edilmis 500 uygulama hatasi olustu!")
    raise RuntimeError("Simulated checkout/database failure for New Relic demo")


@app.route("/api/cpu")
def cpu_endpoint():
    """Kubernetes Pod CPU metriginde kisa sureli sicrama olusturur."""
    ms = min(max(int(request.args.get("ms", "1000")), 100), 3000)
    logger.info(f"CPU yuk testi basladi: {ms}ms")
    end = time.perf_counter() + (ms / 1000.0)
    total = 0.0
    while time.perf_counter() < end:
        total += math.sqrt(random.random() * 10000.0)
    return jsonify({"status": "cpu-ok", "duration_ms": ms, "pod": socket.gethostname()}), 200


@app.route("/api/log", methods=["POST"])
def custom_log():
    """New Relic Logs filtreleme testi icin ozel seviyede log basar."""
    data = request.get_json(silent=True) or {}
    level = str(data.get("level", "INFO")).upper()
    message = str(data.get("message", "Test log mesaji")).replace('"', "'")

    if level == "ERROR":
        logger.error(f"[UI-TEST] {message}")
    elif level == "WARNING":
        logger.warning(f"[UI-TEST] {message}")
    else:
        level = "INFO"
        logger.info(f"[UI-TEST] {message}")

    return jsonify({"status": "logged", "level": level, "message": message, "pod": socket.gethostname()}), 200


if __name__ == "__main__":
    app.run(host="0.0.0.0", port=int(os.getenv("PORT", "8080")))