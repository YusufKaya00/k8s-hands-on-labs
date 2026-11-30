FROM python:3.11-slim

WORKDIR /app

RUN useradd -u 1000 -m appuser

COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

COPY app.py .

USER 1000
EXPOSE 8080

# NEW_RELIC_LICENSE_KEY tanimliysa ajan otomatik devreye girer
CMD ["newrelic-admin", "run-program", "gunicorn", "--bind", "0.0.0.0:8080", "--workers", "2", "--threads", "2", "app:app"]