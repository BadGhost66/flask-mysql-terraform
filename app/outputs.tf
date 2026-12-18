output "aws_region" {
  value = var.aws_region
}
output "builder_public_ip" {
  value       = aws_instance.builder.public_ip
  description = "IP publique du builder. ATTENTION : le builder n'est pas ton ordinateur."
}
output "builder_ssh_example" {
  value       = "ssh -i ~/.ssh/flask-lab-key.pem ubuntu@${aws_instance.builder.public_ip}"
  description = "Ubuntu local : adapter le nom/le chemin de ta cle privee .pem."
}
output "rds_endpoint" {
  value = var.enable_database ? aws_db_instance.db[0].address : "(RDS non cree : phase 2)"
}
output "flask_ami_id" {
  value = var.enable_ami ? aws_ami_from_instance.flask[0].id : "(AMI non creee : phase 4)"
}
output "application_url" {
  value = var.enable_runtime ? "http://${aws_lb.public[0].dns_name}" : "(application pas encore lancee : phase 5)"
}
output "reminder" {
  value = "Lab HTTP temporaire : ne pas y saisir de donnees personnelles. AMI contient .env (compromis lab). Le mot de passe RDS est write-only et non stocke dans le state."
}
