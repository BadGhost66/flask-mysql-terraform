"""Contrôles statiques limités (PAS un remplacement de terraform validate)."""
from pathlib import Path
import re
root=Path(__file__).resolve().parents[1]
files=list(root.glob('*.tf'))
allcode='\n'.join(f.read_text() for f in files)
var_defs=set(re.findall(r'variable\s+"([A-Za-z0-9_]+)"',allcode))
var_refs=set(re.findall(r'\bvar\.([A-Za-z0-9_]+)',allcode))
missing=var_refs-var_defs
assert not missing, f'Variables non declarees : {missing}'
res_defs=set(re.findall(r'resource\s+"([\w]+)"\s+"([\w]+)"',allcode))
assert ('aws_vpc','lab') in res_defs
assert ('aws_ami_from_instance','flask') in res_defs
assert ('aws_db_instance','db') in res_defs
assert not re.search(r'resource\s+"aws_vpc_endpoint"|resource\s+"aws_secretsmanager_',allcode)
assert 'password_wo' in (root/'database.tf').read_text()
assert 'ephemeral   = true' in (root/'variables.tf').read_text()
assert 'manage_master_user_password' not in allcode
# Vérifier que le builder n'utilise pas de secret manager, que runtime user-data ne telecharge pas.
comp=(root/'compute.tf').read_text()
assert 'aws_ami_from_instance.flask[0].id' in comp
assert 'systemctl enable --now flask-lab.service' in comp
assert 'apt-get' not in comp and 'git clone' not in comp
docs = root.parent / 'explication'  # ZIP fourni : Flask_Terraform/app et Flask_Terraform/explication
assert all((docs/x).exists() for x in ['GUIDE_DE_A_A_Z.md','FICHIERS_EXPLIQUES.md','PREUVES_ET_LIMITES.md'])
print(f'PASS: {len(files)} fichiers .tf, {len(var_defs)} variables, {len(res_defs)} resources declared; aucun Secrets Manager/endpoint')
