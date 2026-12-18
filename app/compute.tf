resource "aws_instance" "builder" {
  ami                         = data.aws_ami.ubuntu.id
  instance_type               = var.builder_instance_type
  subnet_id                   = aws_subnet.tier["public_a"].id
  associate_public_ip_address = true
  vpc_security_group_ids      = [aws_security_group.builder.id, aws_security_group.app.id]
  key_name                    = var.builder_key_name
  metadata_options { http_tokens = "required" }
  root_block_device {
    volume_size = 16
    volume_type = "gp3"
    encrypted   = true
  }
  tags = { Name = "flask-builder-tf-ne-pas-supprimer-avant-AMI" }
  depends_on = [aws_route.internet]
}

# Le builder est une EC2 REELLE sur AWS. Tu y travailles en SSH.
# L'AMI est créée SEULEMENT après que tu as installé, configuré et testé Flask.
resource "aws_ami_from_instance" "flask" {
  count                   = var.enable_ami ? 1 : 0
  name                    = "flask-lab-tf-v2"
  source_instance_id      = aws_instance.builder.id
  snapshot_without_reboot = false
  tags = { Name = "flask-lab-tf-v2" }
}

resource "aws_lb_target_group" "flask" {
  count       = var.enable_runtime ? 1 : 0
  name        = "flask-lab-tf-v2-tg"
  port        = 5000
  protocol    = "HTTP"
  target_type = "instance"
  vpc_id      = aws_vpc.lab.id
  health_check {
    path                = "/"
    matcher             = "200-399"
    healthy_threshold   = 2
    unhealthy_threshold = 3
    interval            = 30
    timeout             = 5
  }
}

resource "aws_lb" "public" {
  count              = var.enable_runtime ? 1 : 0
  name               = "flask-lab-tf-v2-alb"
  internal           = false
  load_balancer_type = "application"
  security_groups    = [aws_security_group.alb.id]
  subnets            = [aws_subnet.tier["public_a"].id, aws_subnet.tier["public_b"].id]
}
resource "aws_lb_listener" "http" {
  count             = var.enable_runtime ? 1 : 0
  load_balancer_arn = aws_lb.public[0].arn
  port              = 80
  protocol          = "HTTP"
  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.flask[0].arn
  }
}

resource "aws_launch_template" "flask" {
  count                  = var.enable_runtime ? 1 : 0
  name_prefix            = "flask-lab-tf-v2-"
  image_id               = aws_ami_from_instance.flask[0].id
  instance_type          = var.app_instance_type
  vpc_security_group_ids = [aws_security_group.app.id]
  metadata_options { http_tokens = "required" }
  # Pas de Secret Manager, endpoint, IAM, ou téléchargement sur EC2 privées.
  # L'AMI doit déjà contenir le service systemd activé et sa configuration DB.
  user_data = base64encode(<<-EOT
    #!/bin/bash
    set -eu
    systemctl daemon-reload
    systemctl enable --now flask-lab.service
  EOT
  )
  tag_specifications {
    resource_type = "instance"
    tags          = { Name = "flask-asg-tf-v2" }
  }
}
resource "aws_autoscaling_group" "flask" {
  count                     = var.enable_runtime ? 1 : 0
  name                      = "flask-lab-tf-v2-asg"
  min_size                  = 2
  desired_capacity          = 2
  max_size                  = 4
  vpc_zone_identifier       = [aws_subnet.tier["app_a"].id, aws_subnet.tier["app_b"].id]
  target_group_arns         = [aws_lb_target_group.flask[0].arn]
  health_check_type         = "ELB"
  health_check_grace_period = 300
  wait_for_capacity_timeout = "15m"
  launch_template {
    id      = aws_launch_template.flask[0].id
    version = "$Latest"
  }
  depends_on = [aws_lb_listener.http]
  tag {
    key                 = "Name"
    value               = "flask-asg-tf-v2"
    propagate_at_launch = true
  }
}
