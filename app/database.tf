resource "aws_db_subnet_group" "db" {
  count      = var.enable_database ? 1 : 0
  name       = "flask-lab-db-subnets-tf"
  subnet_ids = [aws_subnet.tier["db_a"].id, aws_subnet.tier["db_b"].id]
  tags       = { Name = "flask-lab-db-subnets" }
}

resource "aws_db_instance" "db" {
  count                  = var.enable_database ? 1 : 0
  identifier             = "flask-lab-mysql-tf"
  engine                 = "mysql"
  engine_version         = "8.4"
  instance_class         = var.db_instance_class
  allocated_storage      = 20
  storage_type           = "gp3"
  storage_encrypted      = true
  db_name                = "flask_crud"
  username               = "admin"
  password_wo            = var.db_master_password # Write-only, non stocké dans le state
  password_wo_version    = 1
  db_subnet_group_name   = aws_db_subnet_group.db[0].name
  vpc_security_group_ids = [aws_security_group.db.id]
  publicly_accessible    = false
  multi_az               = true
  backup_retention_period = 1
  auto_minor_version_upgrade = true
  skip_final_snapshot   = true # LAB éphémère seulement : destruction sans snapshot final
  deletion_protection   = false
  apply_immediately     = true

  tags = { Name = "flask-lab-rds-multi-az" }
}
