"""Tests locaux du correctif app.py, sans AWS et sans MySQL."""
import os
import subprocess
import sys
import tempfile
from pathlib import Path

patch = Path(__file__).with_name('fix-flask-for-rds.py')
# Fixture inspirée des deux fonctions du dépôt GitHub vérifiées.
fixture = '''from flask import Flask
import mysql.connector
import os
from dotenv import load_dotenv
load_dotenv()
def get_db_connection():
    connection = mysql.connector.connect(
        host="localhost",
        port=3306,
        user=os.getenv('USER'),
        password=os.getenv('PASS'),
        database="flask_crud"
    )
    return connection

def init_db():
    connection = mysql.connector.connect(
        host="localhost",
        port=3306,
        user=os.getenv('USER'),
        password=os.getenv('PASS')
    )
    cursor = connection.cursor()
    cursor.execute("CREATE DATABASE IF NOT EXISTS flask_crud")
    cursor.execute("USE flask_crud")
    cursor.execute("""
        CREATE TABLE IF NOT EXISTS users (
            id INT AUTO_INCREMENT PRIMARY KEY,
            name VARCHAR(100) NOT NULL,
            email VARCHAR(100) NOT NULL
        )
    """)
    connection.commit()
    cursor.close()
    connection.close()

init_db()
'''
with tempfile.TemporaryDirectory() as d:
    target = Path(d) / 'app.py'
    target.write_text(fixture, encoding='utf-8')
    (Path(d) / '.env').write_text('USER=ancien\n', encoding='utf-8')
    env = {**os.environ, 'FLASK_APP_FILE': str(target)}
    proc = subprocess.run([sys.executable, str(patch)], env=env, capture_output=True, text=True)
    assert proc.returncode == 0, proc.stderr
    result = target.read_text()
    assert result.count('DB_HOST') == 1, result
    assert result.count('DB_USER') == 1
    assert result.count('DB_PASS') == 1
    assert result.count('DB_NAME') == 1
    assert 'CREATE DATABASE' not in result
    assert 'cursor.execute("USE flask_crud")' not in result
    assert result.count('CREATE TABLE IF NOT EXISTS users') == 1
    assert 'host="localhost"' not in result
    assert not (Path(d) / '.env').exists(), 'ancien env non supprimé'
    compile(result, str(target), 'exec')
    # Une nouvelle configuration doit survivre aux réexécutions du correctif.
    (Path(d) / '.env').write_text('DB_USER=flask_app\n', encoding='utf-8')
    proc2 = subprocess.run([sys.executable, str(patch)], env=env, capture_output=True, text=True)
    assert proc2.returncode == 0, proc2.stderr
    assert target.read_text() == result
    assert (Path(d) / '.env').read_text() == 'DB_USER=flask_app\n'
    target.write_text('def unexpected(): pass')
    proc3 = subprocess.run([sys.executable, str(patch)], env=env, capture_output=True, text=True)
    assert proc3.returncode != 0 and 'STOP' in (proc3.stderr + proc3.stdout)
print('PASS : correctif RDS + app user + init_db, idempotence et refus des sources inattendues')
