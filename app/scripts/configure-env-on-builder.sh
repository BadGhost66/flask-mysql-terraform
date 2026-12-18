#!/usr/bin/env bash
# Exécution INTERACTIVE sur le builder, une fois RDS disponible et Flask installé.
# À partir du compte maître RDS, crée un utilisateur MySQL applicatif limité
# à flask_crud, puis écrit uniquement ses identifiants dans .env (mode 0600).
# Ne stocke PAS le mot de passe administrateur dans un fichier.
set -euo pipefail
APP=/home/ubuntu/flask-mysql-crud-app
[ -x "$APP/.venv/bin/python" ] || { echo 'STOP : .venv absent, lancer install-builder.sh'; exit 1; }
cd "$APP"
"$APP/.venv/bin/python" - <<'PY'
from getpass import getpass
from pathlib import Path
import os
import re
import secrets
import tempfile
import mysql.connector

app = Path('/home/ubuntu/flask-mysql-crud-app')
endpoint = input('Endpoint RDS (sans :3306) : ').strip()
db_name = input('Base MySQL [flask_crud] : ').strip() or 'flask_crud'
master_user = input('Compte administrateur RDS [admin] : ').strip() or 'admin'
app_user = input('Compte dédié Flask [flask_app] : ').strip() or 'flask_app'

if not re.fullmatch(r'[a-zA-Z0-9.-]+', endpoint):
    raise SystemExit('STOP : endpoint RDS invalide')
for name, value in [('base', db_name), ('compte maître', master_user), ('compte applicatif', app_user)]:
    if not re.fullmatch(r'[A-Za-z0-9_]+', value):
        raise SystemExit(f'STOP : nom invalide : {name}')
if master_user == app_user:
    raise SystemExit('STOP : le compte applicatif doit être distinct du compte administrateur')

master_password = getpass('Mot de passe ADMIN RDS (non affiché, non enregistré) : ')
if not master_password:
    raise SystemExit('STOP : mot de passe administrateur vide')
# Uniquement des caractères hexadécimaux ; compatible MySQL, dotenv et systemd.
app_password = secrets.token_hex(24)

try:
    cnx = mysql.connector.connect(
        host=endpoint, port=3306, user=master_user, password=master_password,
        database=db_name, connection_timeout=15
    )
    cursor = cnx.cursor()
    # Les identifiants SQL sont validés strictement ci-dessus. Les quotes n'y figurent pas.
    cursor.execute(f"CREATE USER IF NOT EXISTS '{app_user}'@'%' IDENTIFIED BY '{app_password}'")
    # Réexécuter le script fait tourner le mot de passe applicatif : refaire l'AMI après.
    cursor.execute(f"ALTER USER '{app_user}'@'%' IDENTIFIED BY '{app_password}'")
    cursor.execute(
        f"GRANT SELECT, INSERT, UPDATE, DELETE, CREATE ON `{db_name}`.* TO '{app_user}'@'%'"
    )
    cnx.commit()
    cursor.close()
    cnx.close()

    # Prouve que le nouveau compte peut se connecter à la bonne base RDS.
    check = mysql.connector.connect(
        host=endpoint, port=3306, user=app_user, password=app_password,
        database=db_name, connection_timeout=15
    )
    cur = check.cursor()
    cur.execute('SELECT DATABASE(), CURRENT_USER()')
    database, principal = cur.fetchone()
    cur.close()
    check.close()
    if database != db_name:
        raise RuntimeError('base renvoyée inattendue')
except mysql.connector.Error as exc:
    raise SystemExit(f'STOP : échec SQL RDS (vérifier endpoint, accès 3306, compte master) : {exc}')
finally:
    # Le mot de passe maître n'est jamais écrit dans .env.
    master_password = None

contents = (
    f'DB_HOST={endpoint}\nDB_PORT=3306\nDB_NAME={db_name}\n'
    f'DB_USER={app_user}\nDB_PASS={app_password}\n'
)
# Fichier temporaire à permission restrictive, puis remplacement atomique.
fd, name = tempfile.mkstemp(prefix='.env.', dir=app)
try:
    os.fchmod(fd, 0o600)
    with os.fdopen(fd, 'w', encoding='utf-8') as f:
        f.write(contents)
    os.replace(name, app / '.env')
except Exception:
    if os.path.exists(name):
        os.unlink(name)
    raise
print(f'OK : compte applicatif {app_user} opérationnel sur {database}.')
print('OK : .env privé (0600) créé SANS identifiants du compte administrateur.')
print('ATTENTION : .env sera capturé dans l\'AMI du lab. Ne pas le publier.')
PY
