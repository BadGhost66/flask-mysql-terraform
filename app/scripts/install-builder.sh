#!/usr/bin/env bash
# A LANCER sur l'EC2 BUILDER via SSH, PAS dans PowerShell.
set -euo pipefail
sudo apt-get update
sudo DEBIAN_FRONTEND=noninteractive apt-get install -y python3 python3-venv python3-pip git curl netcat-openbsd default-mysql-client
if [ ! -d /home/ubuntu/flask-mysql-crud-app ]; then
  git clone https://github.com/lovnishverma/flask-mysql-crud-app.git /home/ubuntu/flask-mysql-crud-app
fi
cd /home/ubuntu/flask-mysql-crud-app
python3 -m venv .venv
.venv/bin/python -m pip install --upgrade pip
.venv/bin/python -m pip install -r requirements.txt gunicorn
python3 /home/ubuntu/fix-flask-for-rds.py
sudo chown -R ubuntu:ubuntu /home/ubuntu/flask-mysql-crud-app
python3 -m py_compile app.py
printf '\nINSTALLATION DE BASE TERMINEE. Ne crée PAS encore l AMI : configurer .env, RDS, systemd puis tester.\n'
