# AUCUN VPC Endpoint et AUCUN Secrets Manager : choix explicite du lab manuel.
resource "aws_security_group" "builder" {
  name        = "flask-builder-ssh-tf"
  description = "Acces SSH au builder uniquement depuis ton IP"
  vpc_id      = aws_vpc.lab.id
  ingress {
    description = "SSH depuis ordinateur operateur"
    protocol    = "tcp"
    from_port   = 22
    to_port     = 22
    cidr_blocks = [var.builder_ssh_cidr]
  }
  egress {
    protocol    = "-1"
    from_port   = 0
    to_port     = 0
    cidr_blocks = ["0.0.0.0/0"]
  }
  tags = { Name = "sg-flask-builder" }
}
resource "aws_security_group" "alb" {
  name        = "flask-alb-tf"
  description = "HTTP public de laboratoire"
  vpc_id      = aws_vpc.lab.id
  ingress {
    protocol    = "tcp"
    from_port   = 80
    to_port     = 80
    cidr_blocks = ["0.0.0.0/0"]
  }
  egress {
    protocol    = "-1"
    from_port   = 0
    to_port     = 0
    cidr_blocks = ["0.0.0.0/0"]
  }
  tags = { Name = "sg-flask-alb" }
}
resource "aws_security_group" "app" {
  name        = "flask-app-tf"
  description = "Flask Gunicorn 5000 uniquement depuis ALB"
  vpc_id      = aws_vpc.lab.id
  ingress {
    protocol        = "tcp"
    from_port       = 5000
    to_port         = 5000
    security_groups = [aws_security_group.alb.id]
  }
  egress {
    protocol    = "-1"
    from_port   = 0
    to_port     = 0
    cidr_blocks = ["0.0.0.0/0"]
  }
  tags = { Name = "sg-flask-app" }
}
resource "aws_security_group" "db" {
  name        = "flask-rds-tf"
  description = "MySQL 3306 depuis EC2 Flask et builder uniquement"
  vpc_id      = aws_vpc.lab.id
  ingress {
    protocol        = "tcp"
    from_port       = 3306
    to_port         = 3306
    security_groups = [aws_security_group.app.id]
  }
  egress {
    protocol    = "-1"
    from_port   = 0
    to_port     = 0
    cidr_blocks = ["0.0.0.0/0"]
  }
  tags = { Name = "sg-flask-rds" }
}
