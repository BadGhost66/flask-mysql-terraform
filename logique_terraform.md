# Comprendre le fonctionnement d'un déploiement Terraform sur AWS

## De la configuration écrite aux ressources réelles

Terraform est un outil d'**Infrastructure as Code (IaC)**,  au lieu de créer les ressources AWS une par une dans la console, on décrit dans des fichiers la configuration souhaitée. Terraform compare cette configuration à l'état de l'infrastructure qu'il gère, prépare un plan, puis utilise le **provider AWS** pour effectuer les opérations nécessaires au moyen des API AWS.

```mermaid
flowchart LR
    A[PC Ubuntu : fichiers .tf] --> B[Terraform CLI]
    B --> C[Provider AWS]
    C -->|Requêtes API authentifiées| D[AWS : VPC, EC2, RDS, ALB...]
    D -->|Identifiants et attributs| C
    C --> B
    B --> E[State et outputs]
```

## Comment Terraform accède au compte AWS

AWS ne laisse pas Terraform créer des ressources sans authentification ni autorisation. Avant de lancer le déploiement, l'opérateur dispose d'une identité AWS habilitée (par exemple une session IAM Identity Center, ou un profil utilisateur IAM autorisé pour le laboratoire).

**AWS CLI et Terraform ont des rôles différents :** AWS CLI permet notamment de configurer et de vérifier un profil, tandis que Terraform s'appuie sur le provider AWS pour appeler les API. Le provider sait lui aussi obtenir des identifiants via les mécanismes AWS standard ; il ne lance pas obligatoirement `aws` à chaque requête.

Sous Ubuntu, AWS CLI utilise en général ces fichiers :

```text
~/.aws/config        # Profils, régions, paramètres SSO, etc.
~/.aws/credentials   # Identifiants éventuels pour les profils avec clés
```

La variable d'environnement `AWS_PROFILE` indique le profil à utiliser. Exemple :

```bash
export AWS_PROFILE=flask-lab
aws sts get-caller-identity
```

La commande STS est un **contrôle d'identité** : elle permet de vérifier que la session pointe vers le compte AWS souhaité. Le provider AWS peut ensuite utiliser le profil sélectionné et la région indiquée dans `providers.tf`. AWS décide, grâce aux politiques IAM effectives de cette identité, quelles API sont autorisées.

Tous les `.tf` situés directement dans `app/` participent à **une seule configuration**, même s'ils portent des noms différents (`network.tf`, `database.tf`, `compute.tf`). Les noms ne dictent pas l'ordre de création. Le dossier peut également contenir des scripts Bash, des fichiers Python, des exemples de variables et de la documentation ; Terraform ne les interprète pas automatiquement comme du HCL.

## Le cycle de vie d'un projet Terraform

| Commande | Ce qui se passe |
|---|---|
| `terraform init` | Prépare le répertoire de travail et installe les providers ou modules nécessaires. |
| `terraform fmt` | Uniformise la présentation des fichiers HCL. |
| `terraform validate` | Vérifie la cohérence structurelle de la configuration ; ne prouve pas qu'AWS acceptera chaque ressource. |
| `terraform plan` | Compare le code, le state et les ressources connues, puis affiche les opérations envisagées. |
| `terraform apply` | Exécute un plan approuvé en appelant les API AWS. |
| `terraform output` | Affiche les informations publiées par les blocs `output`. |
| `terraform state` | Permet d'inspecter ou de gérer avec précaution la correspondance entre ressources Terraform et objets AWS. |
| `terraform destroy` | Prépare puis exécute la suppression des ressources gérées, sous réserve des dépendances et protections AWS. |


## Terraform ne fait pas disparaître les besoins d'administration Linux

Dans ce laboratoire, Terraform crée notamment un **builder EC2 linux** dans AWS. La machine virtuelle existe alors dans AWS, mais elle n'est pas encore configurée comme serveur Flask.

L'opérateur se connecte depuis son PC Ubuntu avec SSH. Sur **le terminal de la machine distante**, il exécute les scripts d'installation : paquets Ubuntu, clonage du dépôt Flask, environnement Python, configuration RDS, Gunicorn et service systemd.

Lorsque les tests réussissent, Terraform peut faire capturer le disque du builder sous forme d'AMI. Les deux instances privées de l'ASG sont alors créées depuis l'AMI ; leur `user_data` démarre le service déjà installé. Cette séparation illustre deux métiers distincts : **provisionner l'infrastructure** et **configurer les systèmes/applications**.

## Ce que Terraform sait et ne sait pas garantir

Terraform est déclaratif, on décrit l'état désiré, puis il calcule le plan d'action. Les références entre ressources forment un **graphe de dépendances** ; par exemple, un sous-réseau dépend du VPC, et l'ASG dépend de son Launch Template et des paramètres qu'il référence. Il est normal que les opérations soient parallélisées quand leurs dépendances le permettent.

Terraform ne garantit pas qu'une application sera fonctionnelle simplement parce qu'une ressource AWS est créée. Un ALB peut exister alors que ses cibles sont `Unhealthy` ; une instance EC2 peut être `running` alors que Gunicorn a échoué. Les tests fonctionnels et la surveillance restent donc indispensables.

Le projet utilise des variables `enable_database`, `enable_ami` et `enable_runtime` pour contrôler le moment où chaque groupe de ressources est ajouté. Ces variables ne créent pas trois états indépendants, **elles modifient une même configuration dans un même state**.

## Conclusion

Avec Terraform, on ne change pas l'objectif de Flask, on change **la méthode de construction de l'infrastructure**. Le code HCL devient une description versionnable des ressources, `plan` facilite la revue des changements, `apply` automatise les appels API AWS et le state permet de suivre les objets créés. Le déploiement reste un processus complet qui comprend l'installation applicative, la validation réelle, l'analyse des coûts et le nettoyage.

**Références officielles :** [Initialiser un dossier Terraform](https://developer.hashicorp.com/terraform/cli/init) · [Données sensibles, variables éphémères et arguments write-only](https://developer.hashicorp.com/terraform/language/manage-sensitive-data) · [Authentification du provider AWS](https://registry.terraform.io/providers/hashicorp/aws/latest/docs).
