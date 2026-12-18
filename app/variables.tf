variable "aws_region" {
  description = "Région AWS. Par défaut Irlande."
  type        = string
  default     = "eu-west-1"
}

variable "builder_key_name" {
  description = "Nom d'une paire de clés EC2 déjà créée DANS la région choisie. Ne pas mettre le chemin du .pem."
  type        = string
}

variable "builder_ssh_cidr" {
  description = "Ton IP PUBLIQUE actuelle /32 pour SSH vers le builder (exemple fictif 203.0.113.10/32)."
  type        = string
  validation {
    condition     = can(cidrhost(var.builder_ssh_cidr, 0)) && endswith(var.builder_ssh_cidr, "/32") && var.builder_ssh_cidr != "0.0.0.0/32"
    error_message = "Utilise ton adresse IPv4 publique personnelle avec /32."
  }
}

variable "builder_instance_type" {
  type    = string
  default = "t3.small"
}
variable "app_instance_type" {
  type    = string
  default = "t3.micro"
}
variable "db_instance_class" {
  description = "Classe RDS compatible MySQL 8.4 et Multi-AZ dans la région choisie."
  type        = string
  default     = "db.t3.small"
}

variable "enable_database" {
  description = "Phase 2 : créer RDS avant de préparer l'AMI."
  type        = bool
  default     = false
}
variable "enable_ami" {
  description = "Phase 4 : capturer l'AMI UNIQUEMENT après validation de l'installation sur le builder."
  type        = bool
  default     = false
}
variable "enable_runtime" {
  description = "Phase 5 : ALB + Launch Template + ASG privés après AMI disponible."
  type        = bool
  default     = false
}

variable "db_master_password" {
  description = "Mot de passe de laboratoire pour RDS. Uniquement via TF_VAR_db_master_password, jamais dans Git. Variable éphémère : le mot de passe n'est pas conservé dans le state Terraform."
  type        = string
  sensitive   = true
  ephemeral   = true # Terraform >= 1.11 ; pas dans le plan/state
  default     = null
}
