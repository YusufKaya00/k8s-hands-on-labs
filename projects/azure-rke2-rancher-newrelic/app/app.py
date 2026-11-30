import logging
import os
import random
import socket
import time
from flask import Flask, jsonify

app = Flask(__name__)

logging.basicConfig(
    level=logging.INFO,
    format='{"time":"%(asctime)s","level":"%(levelname)s","msg":"%(message)s"}',
)
logger = logging.getLogger("demo-web")

APP_VERSION = os.getenv("APP_VERSION", "1.0.0")
ITEMS = [
    {"id": 1, "name": "Azure RKE2 Cluster", "status": "active"},
    {"id": 2, "name": "Rancher Management UI", "status": "active"},
    {"id": 3, "name": "New Relic Observability", "status": "monitoring"},
]


@app.route("/")
def index():
    logger.info("Ana sayfa istegi alindi")
    return jsonify(
        {
            "app": "demo-web",
            "version": APP_VERSION,
            "pod": socket.gethostname(),
            "endpoints": ["/healthz", "/api/items", "/api/slow", "/api/error"],
        }
    )


@app.route("/healthz")
def healthz():
    return jsonify({"status": "ok"}), 200


@app.route("/api/items")
def get_items():
    logger.info("Items listelendi")
    return jsonify({"count": len(ITEMS), "items": ITEMS}), 200


@app.route("/api/slow")
def slow_endpoint():
    """New Relic APM'de yavas transaction / latency grafigi gormek icin."""
    delay = round(random.uniform(1.2, 2.8), 2)
    logger.warning(f"Yavas istek simule ediliyor: {delay}s")
    time.sleep(delay)
    return jsonify({"status": "slow-ok", "delay_seconds": delay}), 200


@app.route("/api/error")
def error_endpoint():
    """New Relic APM'de Error Rate ve Logs icinde ERROR kaydi gormek icin."""
    logger.error("Simule edilmis 500 uygulama hatasi olustu!")
    raise RuntimeError("Simulated checkout/database failure for New Relic demo")


if __name__ == "__main__":
    app.run(host="0.0.0.0", port=int(os.getenv("PORT", "8080")))
