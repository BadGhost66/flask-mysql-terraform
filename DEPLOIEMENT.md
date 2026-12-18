# Déploiement Flask sur AWS avec Terraform

## 1. Objet du document

Ce document présente **la mise en œuvre avec Terraform** de l'architecture Flask déjà conçue lors du déploiement manuel. Il ne reprend pas toute l'étude du réseau, des Security Groups ou de l'application Flask car ces aspects sont décrits dans le dépôt manuel de référence (lien à ajouter dans le `README.md`).

Le déploiement Terraform sépare deux opérations complémentaires : **provisionner l'infrastructure AWS** au moyen de fichiers `.tf`, puis **préparer les logiciels sur une EC2 builder** au moyen de scripts Linux. Une image AMI issue du builder permet ensuite de lancer les instances Flask définitives.


L'authentification AWS a été configurée avant l'exécution des commandes Terraform, via un profil AWS CLI ou une session IAM Identity Center. Le provider réutilise les identifiants autorisés à travers la chaîne de recherche AWS ; les clés d'accès ne sont pas inscrites dans les `.tf`.

Le nom d'une paire de clés EC2 **déjà créée** dans la région et l'adresse IPv4 publique autorisée à se connecter au builder (`/32`) sont fournis dans les variables. Le fichier privé `.pem` reste sur le poste local, hors du dépôt.

## 3. Organisation des fichiers et interactions

Terraform considère **l'ensemble des fichiers `.tf` du dossier `app/` comme une seule configuration**. Le découpage par fichier sert à organiser le projet, pas à imposer un ordre d'exécution. Les références et les conditions `enable_*` déterminent les dépendances et les phases.

| Fichier | Rôle et principales configurations |
|---|---|
| `versions.tf` | Exige Terraform `>= 1.11.0, < 2.0.0` et le provider `hashicorp/aws` en version `~> 6.0`. |
| `providers.tf` | Initialise le provider dans `var.aws_region` et définit des tags communs. Recherche les deux AZ disponibles et une AMI Ubuntu Server 24.04 `x86_64` publiée par Canonical, utilisée pour le builder. |
| `variables.tf` | Définit la région, les paramètres SSH, les types d'instance, la classe RDS, les indicateurs `enable_database`, `enable_ami`, `enable_runtime` et le mot de passe maître RDS transmis par variable éphémère. |
| `terraform.tfvars.example` | Modèle des valeurs à personnaliser. Il est copié localement en `terraform.tfvars` ; ce dernier n'est pas destiné au dépôt public. |
| `network.tf` | Déclare le VPC `10.0.0.0/16`, six sous-réseaux sur deux AZ, l'Internet Gateway, les routes et les associations de tables. Les sous-réseaux privés ne possèdent pas de route NAT/Internet. |
| `security.tf` | Déclare les quatre SG : SSH du builder limité à l'IP de l'opérateur, HTTP public vers l'ALB (80), trafic ALB vers Flask (5000) et trafic Flask/builder vers MySQL (3306). |
| `database.tf` | Crée conditionnellement le DB Subnet Group et RDS MySQL 8.4 Multi-AZ, privé et chiffré, avec la base initiale `flask_crud`. Utilise `password_wo` pour ne pas stocker le mot de passe maître dans le plan et le state. |
| `compute.tf` | Crée le builder Ubuntu public, capture son AMI après préparation, puis crée conditionnellement Target Group, ALB, Listener, Launch Template et Auto Scaling Group (2 EC2 désirées, capacité max. 4). |
| `outputs.tf` | Expose la région, l'IP publique du builder, la commande SSH indicative, l'endpoint RDS, l'ID de l'AMI et l'URL publique de l'application. |

### Variables qui pilotent les phases

Les paramètres `aws_region`, `builder_key_name`, `builder_ssh_cidr`, `builder_instance_type`, `app_instance_type` et `db_instance_class` adaptent l'environnement sans changer les ressources HCL.

### Les scripts d'installation

Le dossier `app/scripts/` contient les opérations effectuées **sur le builder**.
| Script | Utilité |
|---|---|
| `install-builder.sh` | Met à jour les index APT, installe Python, Git, le client MySQL et les utilitaires, clone l'application Flask, crée le `venv`, installe les dépendances et Gunicorn puis appelle le correctif Python. |
| `fix-flask-for-rds.py` | Adapte les connexions MySQL à `DB_HOST`, `DB_USER`, `DB_PASS` et `DB_NAME`, et crée que la table `users`. **Il ne crée pas le `.env`.** |
| `configure-env-on-builder.sh` | Demande le DNS RDS et le compte maître `admin` de façon interactive ; crée l'utilisateur dédié `flask_app`, lui attribue des droits limités à `flask_crud`, vérifie son accès puis génère un `.env` privé (0600) contenant uniquement les identifiants applicatifs. |
| `install-systemd.sh` | Installe et active le service `flask-lab.service`, qui démarre Gunicorn sur le port 5000 au démarrage d'Ubuntu. |
| `test-local.py` et `test-structure.py` | Scripts de contrôle locaux des adaptations et de certains éléments du projet ; ils ne remplacent pas un test AWS réel. |

Ainsi, Terraform **crée** le builder ; SSH permet d'y accéder ; les scripts y **préparent** Flask ; Terraform **capture** cette machine comme AMI ; puis AWS démarre les deux instances privées à partir de cette image.

## 4. Déroulement du déploiement

### Phase A — Préparer la configuration

Après l'installation de Terraform et d'AWS CLI sur Ubuntu, l'opérateur ouvre le répertoire `app/`, copie `terraform.tfvars.example` vers `terraform.tfvars` et renseigne la région, la paire de clés, l'IP autorisée et les caractéristiques des instances. Il vérifie ensuite le compte AWS cible à l'aide de `aws sts get-caller-identity`.

Les premières commandes ont des fonctions différentes :

```bash
terraform init               # Initialise le dossier et installe le provider
terraform fmt -recursive     # Formate les fichiers HCL
terraform validate          # Vérifie la cohérence formelle de la configuration
terraform plan -out=flask-01.tfplan  # Produit un plan de changements
terraform show flask-01.tfplan      # Permet de relire le plan enregistré
```

Le nom `flask-01.tfplan` est choisi par l'opérateur : ce fichier est **créé par `plan`** et ne fait pas partie des sources initiales. Aucune ressource n'est créée par `init`, `fmt`, `validate`, `plan` ou `show`.

### Phase B — Créer le réseau et le builder

Après vérification du plan de la phase 1 :

```bash
terraform apply flask-01.tfplan
terraform output builder_public_ip
```

Terraform crée le réseau, les SG et une EC2 builder Amazon linux publique. Le builder dispose d'une route Internet et d'une IP publique, ce qui permet d'y accéder en SSH et d'y télécharger les paquets. La clé privée SSH utilisée pour s'y connecter reste sur le PC Ubuntu local.

### Phase C — Provisionner RDS avant de capturer l'AMI

`enable_database = true` est activé dans `terraform.tfvars` et un nouveau plan est généré. RDS est créée dans les sous-réseaux privés de la base. La variable d'environnement `TF_VAR_db_master_password` permet de transmettre le mot de passe maître sans l'inscrire dans le code Terraform ; le fichier `database.tf` utilise l'argument write-only `password_wo`.

Après `apply`, l'opérateur récupère `terraform output rds_endpoint`. Ce DNS servira à configurer la connexion de Flask depuis le builder. Il n'est pas nécessaire de rendre RDS publique.

### Phase D — Installer et tester Flask sur le builder

Depuis le terminal local, les scripts sont copiés sur l'EC2 avec `scp`, puis l'opérateur s'y connecte avec `ssh`. **À partir de cette étape, les commandes d'installation s'exécutent sur la machine AWS**, et non sur son PC.

Sur le builder, `install-builder.sh` prépare Python, les bibliothèques Flask, Gunicorn et le correctif RDS. Le script interactif `configure-env-on-builder.sh` renseigne l'endpoint réel et les identifiants de connexion. `install-systemd.sh` rend le lancement de Flask automatique.

La validation avant capture comprend : connexion MySQL à RDS, état actif de `flask-lab.service`, réponse HTTPS de Flask sur `127.0.0.1:5000` et tests de l'application avec des données fictives. Cette validation est indispensable : les futures EC2 privées n'ont pas de sortie Internet directe leur permettant de refaire l'installation.

### Phase E — Capturer l'AMI

Après test concluant, `enable_ami = true` active `aws_ami_from_instance.flask`. Terraform fait créer une AMI à partir du disque de l'EC2 builder. Elle contient le code Flask, le venv Python, Gunicorn, le service systemd et le `.env` du lab.


Le builder demeure une ressource gérée par Terraform dans cette version ; il ne doit pas être supprimé manuellement en cours de déploiement sans tenir compte du state.

### Phase F — Activer l'application définitive

Avec `enable_runtime = true`, Terraform ajoute l'ALB public, le Target Group sur le port 5000, le listener HTTP sur 80, le Launch Template et l'ASG. L'ASG crée deux instances privées depuis l'AMI et les enregistre comme cibles du load balancer.

Le `user_data` du Launch Template ne réinstalle pas Flask : il active `flask-lab.service`, déjà préparé dans l'image. Une fois les cibles saines, `terraform output application_url` retourne le DNS public de l'ALB.

### Phase G — Vérifier, documenter et nettoyer

Les vérifications attendues portent sur les fonctionnalités CRUD, la persistance dans RDS, les deux cibles saines, le remplacement contrôlé d'une instance ASG, l'isolation de la base et l'absence d'accès direct aux EC2 privées. Les captures sont prises **uniquement après succès réel** des tests.

Enfin, `terraform plan -destroy` permet de consulter les suppressions prévues, puis `terraform destroy` détruit les ressources gérées. Un contrôle de la console AWS est nécessaire pour confirmer l'absence de ressources facturables résiduelles, notamment les snapshots EBS associés à l'AMI.

## 5. Interactions entre les composants Terraform

Les fichiers ne sont pas exécutés séquentiellement : Terraform établit un **graphe de dépendances** à partir des références. Par exemple, un sous-réseau utilise `aws_vpc.lab.id`, donc le VPC doit exister avant le sous-réseau. RDS dépend de son DB Subnet Group et de son SG ; la capture AMI dépend du builder ; le Launch Template utilise l'AMI créée ; l'ASG utilise le Launch Template et les sous-réseaux applicatifs.

Le fonctionnement peut se résumer ainsi : **variables → ressources HCL → dépendances → plan → appels API AWS → ressources créées → state et outputs**.

Le `state` est conservé localement dans cette version. Il permet à Terraform d'identifier les ressources qu'il a créées et de calculer les changements ultérieurs. Les commandes des phases 2, 4 et 5 réutilisent ce même state ; elles ne recréent pas intégralement l'architecture.

## 6. Contrôles de qualité et limites connues
< **a faire atention**>
**Point à ne pas présenter comme achevé :** le code et les scripts contenus dans l'archive examinée configurent encore Flask avec l'utilisateur maître RDS `admin` par défaut. L'amélioration consistant à créer un utilisateur SQL applicatif moins privilégié a été envisagée, mais **n'est pas encore appliquée au package source examiné**. Le code historique `init_db()` tente par ailleurs de créer la base au démarrage, alors que Terraform définit déjà la base initiale. La préparation du compte dédié exigera donc une modification cohérente du code et des scripts avant de la revendiquer.

Autre limite : le fichier `.env` contenant les identifiants MySQL est inclus dans le disque capturé par l'AMI. L'argument `password_wo` évite de stocker le mot de passe maître dans le plan et le state, **mais ne protège pas les secrets enregistrés ultérieurement sur le builder**. Cette méthode n'est pas adaptée à une mise en production.

Enfin, le succès de `terraform apply` ne démontre pas à lui seul que Flask fonctionne : **les contrôles applicatifs, réseau et de santé doivent être exécutés**.

## 7. Documents de référence

- [README.md](README.md) : présentation du projet Terraform pour le portfolio.
- [logique_terraform.md](TERRAFORM_ET_AWS.md) : fonctionnement général de Terraform, AWS CLI, identifiants, provider, plan, state et commandes.
- Documentation manuelle Flask sur AWS : *lien du dépôt GitHub à renseigner*.
- Références officielles : [Terraform init](https://developer.hashicorp.com/terraform/cli/init), [Terraform sensitive et ephemeral](https://developer.hashicorp.com/terraform/language/manage-sensitive-data).
