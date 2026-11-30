FROM python:3.11-slim

WORKDIR /app

RUN useradd -u 1000 -m appuser

COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

COPY --chown=1000:1000 app.py .
RUN chmod 644 /app/app.py

USER 1000
EXPOSE 8080

CMD ["newrelic-admin", "run-program", "gunicorn", "--bind", "0.0.0.0:8080", "--workers", "2", "--threads", "2", "app:app"]