# Flask sur AWS — Reproduction de l'infrastructure avec Terraform

Ce projet est la **reproduction avec Terraform d'un précédent laboratoire de déploiement manuel d'une application Flask CRUD sur AWS**. Le projet initial visait à héberger une application Python connectée à une base MySQL managée et à la rendre accessible au moyen d'un Application Load Balancer, avec plusieurs instances EC2 réparties entre deux zones de disponibilité.

**L'architecture reste fondamentalement la même. Ce qui change est la manière de la construire :** au lieu de créer successivement les ressources dans la console AWS, elles sont déclarées dans des fichiers HCL et provisionnées par Terraform via les API AWS.

La documentation de l'architecture applicative et de l'infrastructure (réseau, sous-réseaux, sécurité, base de données et disponibilité) appartient au **projet de déploiement manuel**. Ce dépôt se concentre volontairement sur **l'Infrastructure as Code, la préparation de l'AMI et la reproductibilité**.

**Projet manuel de référence :**https://github.com/BadGhost66/flask-mysql-crud-app.git**.

## Objectifs
Cette variante pédagogique privilégie la compréhension de Terraform et la fidélité au lab manuel, l'objectif principale est d'acquerir et consolider nos competences theorique et pratique en Infrastructure As Code avec terraform, les sont objectifs specifiques sont:
- Transcrire une architecture AWS existante en code Terraform lisible et versionnable.
- Comprendre les ressources, leurs références et leurs dépendances.
- Déployer progressivement toute l'infrastructure avec terraform.

## Architecture de l'infrastructure p

```mermaid
flowchart TB
    U[Visiteur HTTPS] --> ALB[ALB public - port 443]
    ALB --> EC2A[EC2 Flask privée - AZ A]
    ALB --> EC2B[EC2 Flask privée - AZ B]
    EC2A --> RDS[(RDS MySQL Multi-AZ)]
    EC2B --> RDS
    AMI --> EC2A
    AMI --> EC2B
```

La topologie repose sur un VPC, six sous-réseaux dans deux zones de disponibilité, un ALB public, deux instances applicatives privées et RDS MySQL Multi-AZ. Le builder temporaire est placé dans un sous-réseau public pour installer et tester Flask **avant** la capture de l'AMI. Les EC2 applicatives ne téléchargent pas leurs dépendances au démarrage.


## Organisation du dépôt

```text
Flask_Terraform/
├── README.md                      # Présentation portfolio (ce fichier)
├── DEPLOIEMENT.md                 # Méthode de déploiement et description des fichiers
├── logique_terraform.md            # Comprendre le fonctionnement de Terraform avec AWS
├── app/
│   ├── versions.tf                # Contraintes de version
│   ├── providers.tf               # Provider AWS, AZ et AMI Ubuntu
│   ├── variables.tf               # Paramètres du déploiement
│   ├── terraform.tfvars.example   # Exemple de valeurs
│   ├── network.tf                 # Réseau et routage
│   ├── security.tf                # Security Groups
│   ├── database.tf                # RDS et DB Subnet Group
│   ├── compute.tf                 # Builder, AMI, ALB, LT et ASG
│   ├── outputs.tf                 # Informations produites après apply
│   └── scripts/
│       ├── install-builder.sh
│       ├── fix-flask-for-rds.py
│       ├── configure-env-on-builder.sh
│       ├── install-systemd.sh
│       ├── test-local.py
│       └── test-structure.py
        
```

La procédure résumée et la description de **chaque fichier Terraform et script** figurent dans [DEPLOIEMENT.md](DEPLOIEMENT.md). Pour comprendre les interactions entre Terraform, le provider AWS, AWS CLI, l'authentification, les plans et le state, voir [logique_terraform.md](logique_terraform.md).

> [!IMPORTANT]
> **Statut du projet : déploiement AWS non effectué.**
>
> Ce projet a fait l'objet d'un travail approfondi de conception, de préparation technique et de documentation. L'architecture, les configurations, les scripts et les procédures de déploiement ont été préparés. Cependant, le déploiement sur une infrastructure AWS réelle n'a pas pu être exécuté en raison d'un problème d'accès à mon compte AWS.
>
