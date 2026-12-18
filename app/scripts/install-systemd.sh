#!/usr/bin/env bash
# A LANCER sur builder, APRES configuration .env et test de RDS.
set -euo pipefail
APP=/home/ubuntu/flask-mysql-crud-app
[ -f "$APP/.env" ] || { echo "STOP : config .env absente"; exit 1; }
[ -x "$APP/.venv/bin/gunicorn" ] || { echo "STOP : gunicorn absent"; exit 1; }
sudo tee /etc/systemd/system/flask-lab.service >/dev/null <<'UNIT'
[Unit]
Description=Flask MySQL CRUD AWS lab (Gunicorn)
After=network-online.target
Wants=network-online.target
[Service]
Type=simple
User=ubuntu
Group=ubuntu
WorkingDirectory=/home/ubuntu/flask-mysql-crud-app
EnvironmentFile=/home/ubuntu/flask-mysql-crud-app/.env
ExecStart=/home/ubuntu/flask-mysql-crud-app/.venv/bin/gunicorn --workers 2 --bind 0.0.0.0:5000 app:app
Restart=always
RestartSec=5
[Install]
WantedBy=multi-user.target
UNIT
sudo systemctl daemon-reload
sudo systemctl enable --now flask-lab
sudo systemctl --no-pager --full status flask-lab
