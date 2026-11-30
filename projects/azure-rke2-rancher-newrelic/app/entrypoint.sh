#!/bin/sh
set -e

if [ -n "$NEW_RELIC_LICENSE_KEY" ]; then
  echo "[INFO] NEW_RELIC_LICENSE_KEY tespit edildi — uygulama New Relic APM ajani ile baslatiliyor..."
  export NEW_RELIC_APP_NAME="${NEW_RELIC_APP_NAME:-demo-web-rke2}"
  export NEW_RELIC_DISTRIBUTED_TRACING_ENABLED="true"
  export NEW_RELIC_APPLICATION_LOGGING_FORWARDING_ENABLED="true"
  exec newrelic-admin run-program gunicorn --bind 0.0.0.0:8080 --workers 2 app:app
else
  echo "[INFO] NEW_RELIC_LICENSE_KEY tanimli degil — standart Gunicorn baslatiliyor..."
  exec gunicorn --bind 0.0.0.0:8080 --workers 2 app:app
fi
