#!/usr/bin/env python3
"""Adapte le dépôt d'origine Flask pour RDS + utilisateur MySQL dédié.

À lancer sur le builder APRÈS le clone et AVANT la configuration .env.
Refuse toute version du code source non reconnue. Exécution idempotente.
Ne crée aucun compte SQL et ne manipule aucun mot de passe.
"""
from pathlib import Path
import os
import re
import tempfile

SOURCE = Path(os.environ.get("FLASK_APP_FILE", "/home/ubuntu/flask-mysql-crud-app/app.py"))
MARKER = "# FLASK_RDS_APP_USER_PATCH_V1"
if not SOURCE.is_file():
    raise SystemExit(f"STOP : fichier introuvable : {SOURCE}")
src = SOURCE.read_text(encoding="utf-8")

if MARKER in src:
    # La répétition ne doit ni modifier le code, ni supprimer un .env déjà configuré.
    if "CREATE DATABASE IF NOT EXISTS" in src or 'host="localhost"' in src:
        raise SystemExit("STOP : code partiellement modifié, examiner app.py")
    print("OK : correctif déjà appliqué, .env conservé s'il existe")
    raise SystemExit(0)

patterns = [
    ('host="localhost"', 'host=os.getenv("DB_HOST")', 2),
    ("user=os.getenv('USER')", 'user=os.getenv("DB_USER")', 2),
    ("password=os.getenv('PASS')", 'password=os.getenv("DB_PASS")', 2),
    ('database="flask_crud"', 'database=os.getenv("DB_NAME", "flask_crud")', 1),
]
for original, replacement, count in patterns:
    actual = src.count(original)
    if actual != count:
        raise SystemExit(
            f"STOP : motif {original!r} attendu {count} fois, trouvé {actual}. "
            "Le dépôt a peut-être changé : vérifier app.py avant de continuer."
        )
    src = src.replace(original, replacement)

# RDS crée déjà le schéma flask_crud dans database.tf.
# Un utilisateur applicatif ne doit pas avoir CREATE DATABASE.
# On remplace uniquement la fonction d'initialisation du dépôt d'origine.
match = re.search(r"(?ms)^def init_db\(\):\n.*?^init_db\(\)[ \t]*$", src)
if match is None:
    raise SystemExit("STOP : fonction init_db() du dépôt original introuvable")
old_function = match.group(0)
if (
    old_function.count("CREATE DATABASE IF NOT EXISTS flask_crud") != 1
    or old_function.count('cursor.execute("USE flask_crud")') != 1
    or old_function.count("CREATE TABLE IF NOT EXISTS users") != 1
):
    raise SystemExit("STOP : contenu de init_db() inattendu, correction non appliquée")

new_function = '''def init_db():
    """Initialise la table dans la base RDS déjà créée par Terraform."""
    # FLASK_RDS_APP_USER_PATCH_V1
    connection = get_db_connection()
    cursor = connection.cursor()
    try:
        cursor.execute("""
            CREATE TABLE IF NOT EXISTS users (
                id INT AUTO_INCREMENT PRIMARY KEY,
                name VARCHAR(100) NOT NULL,
                email VARCHAR(100) NOT NULL
            )
        """)
        connection.commit()
    finally:
        cursor.close()
        connection.close()

init_db()'''
src = src[:match.start()] + new_function + src[match.end():]
if "CREATE DATABASE IF NOT EXISTS" in src or 'host="localhost"' in src:
    raise SystemExit("STOP : présence inattendue d'une ancienne configuration DB")
compile(src, str(SOURCE), "exec")

# Écriture atomique uniquement après validation intégrale du code.
with tempfile.NamedTemporaryFile(
    mode="w", encoding="utf-8", dir=SOURCE.parent, prefix=".app-patch-", delete=False
) as f:
    temp_path = Path(f.name)
    f.write(src)
os.chmod(temp_path, SOURCE.stat().st_mode & 0o777)
os.replace(temp_path, SOURCE)

# Sur un clone neuf, l'éventuel .env fourni avec le dépôt ne doit pas servir.
# Ne supprimer le fichier qu'au premier passage, jamais lors d'une réexécution.
old_env = SOURCE.parent / ".env"
if old_env.exists():
    old_env.unlink()
    print("NOTE : ancien .env du dépôt supprimé ; configurer le nouvel accès RDS.")
print("OK : connexions paramétrables, init_db limité à CREATE TABLE dans DB_NAME.")
