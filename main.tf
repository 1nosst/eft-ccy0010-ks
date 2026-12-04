# EFT CCY0010 - Arquitectura web de 3 capas en AWS (Kevin Salvatierra - KS)
terraform {
  required_providers {
    aws = { source = "hashicorp/aws", version = "~> 5.0" }
  }
}

provider "aws" {
  region = "us-east-1"
}

variable "mi_ip" { type = string }
variable "db_password" {
  type      = string
  sensitive = true
}
variable "s3_url" { type = string }

locals {
  az_a = "us-east-1a"
  az_b = "us-east-1b"
  tags = { Proyecto = "EFT-CCY0010", Estudiante = "Kevin Salvatierra" }
}

# ------------------------------------------------------------------
# RED: VPC en 2 AZ, subredes públicas (web) y privadas (datos)
# ------------------------------------------------------------------
resource "aws_vpc" "main" {
  cidr_block           = "10.30.0.0/16"
  enable_dns_support   = true
  enable_dns_hostnames = true
  tags                 = merge(local.tags, { Name = "VPC-KS" })
}

resource "aws_internet_gateway" "igw" {
  vpc_id = aws_vpc.main.id
  tags   = merge(local.tags, { Name = "IGW-KS" })
}

resource "aws_subnet" "pub_a" {
  vpc_id                  = aws_vpc.main.id
  cidr_block              = "10.30.1.0/24"
  availability_zone       = local.az_a
  map_public_ip_on_launch = true
  tags                    = merge(local.tags, { Name = "SUBNET-PUB-A-KS", Capa = "Web" })
}

resource "aws_subnet" "pub_b" {
  vpc_id                  = aws_vpc.main.id
  cidr_block              = "10.30.2.0/24"
  availability_zone       = local.az_b
  map_public_ip_on_launch = true
  tags                    = merge(local.tags, { Name = "SUBNET-PUB-B-KS", Capa = "Web" })
}

resource "aws_subnet" "priv_a" {
  vpc_id            = aws_vpc.main.id
  cidr_block        = "10.30.11.0/24"
  availability_zone = local.az_a
  tags              = merge(local.tags, { Name = "SUBNET-PRIV-A-KS", Capa = "Datos" })
}

resource "aws_subnet" "priv_b" {
  vpc_id            = aws_vpc.main.id
  cidr_block        = "10.30.12.0/24"
  availability_zone = local.az_b
  tags              = merge(local.tags, { Name = "SUBNET-PRIV-B-KS", Capa = "Datos" })
}

resource "aws_route_table" "pub" {
  vpc_id = aws_vpc.main.id
  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.igw.id
  }
  tags = merge(local.tags, { Name = "RT-PUB-KS" })
}

resource "aws_route_table" "priv" {
  vpc_id = aws_vpc.main.id
  tags   = merge(local.tags, { Name = "RT-PRIV-KS" })
}

resource "aws_route_table_association" "pub_a" {
  subnet_id      = aws_subnet.pub_a.id
  route_table_id = aws_route_table.pub.id
}
resource "aws_route_table_association" "pub_b" {
  subnet_id      = aws_subnet.pub_b.id
  route_table_id = aws_route_table.pub.id
}
resource "aws_route_table_association" "priv_a" {
  subnet_id      = aws_subnet.priv_a.id
  route_table_id = aws_route_table.priv.id
}
resource "aws_route_table_association" "priv_b" {
  subnet_id      = aws_subnet.priv_b.id
  route_table_id = aws_route_table.priv.id
}

# ------------------------------------------------------------------
# SEGURIDAD: SG encadenados (menor privilegio)
# Internet -> ALB:80 -> EC2:80 -> RDS:3306
# ------------------------------------------------------------------
resource "aws_security_group" "alb" {
  name        = "ALB-SG-KS"
  description = "HTTP publico hacia el ALB"
  vpc_id      = aws_vpc.main.id
  ingress {
    description = "HTTP desde Internet"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }
  egress {
    description = "Hacia las instancias web"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = [aws_vpc.main.cidr_block]
  }
  tags = merge(local.tags, { Name = "ALB-SG-KS" })
}

resource "aws_security_group" "web" {
  name        = "WEB-SG-KS"
  description = "HTTP solo desde el ALB, SSH solo desde IP del administrador"
  vpc_id      = aws_vpc.main.id
  ingress {
    description     = "HTTP solo desde el ALB"
    from_port       = 80
    to_port         = 80
    protocol        = "tcp"
    security_groups = [aws_security_group.alb.id]
  }
  ingress {
    description = "SSH solo desde la IP del administrador"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = ["${var.mi_ip}/32"]
  }
  egress {
    description = "Salida (actualizaciones de paquetes, S3, RDS)"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
  tags = merge(local.tags, { Name = "WEB-SG-KS" })
}

resource "aws_security_group" "rds" {
  name        = "RDS-SG-KS"
  description = "MySQL solo desde la capa web"
  vpc_id      = aws_vpc.main.id
  ingress {
    description     = "MySQL solo desde las instancias web"
    from_port       = 3306
    to_port         = 3306
    protocol        = "tcp"
    security_groups = [aws_security_group.web.id]
  }
  tags = merge(local.tags, { Name = "RDS-SG-KS" })
}

# ------------------------------------------------------------------
# BASE DE DATOS: RDS MySQL Multi-AZ en subredes privadas
# ------------------------------------------------------------------
resource "aws_db_subnet_group" "db" {
  name       = "dbsubnet-eft-ks"
  subnet_ids = [aws_subnet.priv_a.id, aws_subnet.priv_b.id]
  tags       = merge(local.tags, { Name = "DBSUBNET-KS" })
}

resource "aws_db_instance" "db" {
  identifier              = "rds-ks"
  engine                  = "mysql"
  instance_class          = "db.t3.micro"
  allocated_storage       = 20
  storage_type            = "gp2"
  db_name                 = "tiendaks"
  username                = "adminks"
  password                = var.db_password
  multi_az                = true
  db_subnet_group_name    = aws_db_subnet_group.db.name
  vpc_security_group_ids  = [aws_security_group.rds.id]
  publicly_accessible     = false
  backup_retention_period = 7
  backup_window           = "06:00-06:30"
  skip_final_snapshot     = true
  deletion_protection     = false
  tags                    = merge(local.tags, { Name = "RDS-KS" })
}

# ------------------------------------------------------------------
# CÓMPUTO: Launch Template + ALB + Target Group + ASG
# ------------------------------------------------------------------
data "aws_ami" "al2023" {
  most_recent = true
  owners      = ["amazon"]
  filter {
    name   = "name"
    values = ["al2023-ami-2023*-x86_64"]
  }
}

resource "aws_launch_template" "web" {
  name                   = "LT-KS"
  image_id               = data.aws_ami.al2023.id
  instance_type          = "t3.micro"
  key_name               = "vockey"
  vpc_security_group_ids = [aws_security_group.web.id]
  iam_instance_profile { name = "LabInstanceProfile" }
  metadata_options {
    http_tokens   = "required"
    http_endpoint = "enabled"
  }
  user_data = base64encode(templatefile("${path.module}/web/user_data.sh", {
    db_host = aws_db_instance.db.address
    db_user = "adminks"
    db_pass = var.db_password
    db_name = "tiendaks"
    s3_url  = var.s3_url
  }))
  tag_specifications {
    resource_type = "instance"
    tags          = merge(local.tags, { Name = "EC2-WEB-KS" })
  }
  tag_specifications {
    resource_type = "volume"
    tags          = merge(local.tags, { Name = "EBS-WEB-KS" })
  }
  tags = merge(local.tags, { Name = "LT-KS" })
}

resource "aws_lb" "alb" {
  name               = "ALB-KS"
  internal           = false
  load_balancer_type = "application"
  security_groups    = [aws_security_group.alb.id]
  subnets            = [aws_subnet.pub_a.id, aws_subnet.pub_b.id]
  tags               = merge(local.tags, { Name = "ALB-KS" })
}

resource "aws_lb_target_group" "tg" {
  name     = "TG-KS"
  port     = 80
  protocol = "HTTP"
  vpc_id   = aws_vpc.main.id
  health_check {
    path                = "/health.php"
    matcher             = "200"
    interval            = 15
    timeout             = 5
    healthy_threshold   = 2
    unhealthy_threshold = 2
  }
  tags = merge(local.tags, { Name = "TG-KS" })
}

resource "aws_lb_listener" "http" {
  load_balancer_arn = aws_lb.alb.arn
  port              = 80
  protocol          = "HTTP"
  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.tg.arn
  }
  tags = merge(local.tags, { Name = "LISTENER-HTTP-KS" })
}

resource "aws_autoscaling_group" "asg" {
  name                      = "ASG-KS"
  min_size                  = 2
  desired_capacity          = 2
  max_size                  = 4
  vpc_zone_identifier       = [aws_subnet.pub_a.id, aws_subnet.pub_b.id]
  target_group_arns         = [aws_lb_target_group.tg.arn]
  health_check_type         = "ELB"
  health_check_grace_period = 180
  launch_template {
    id      = aws_launch_template.web.id
    version = "$Latest"
  }
  tag {
    key                 = "Name"
    value               = "EC2-WEB-KS"
    propagate_at_launch = true
  }
  tag {
    key                 = "Proyecto"
    value               = "EFT-CCY0010"
    propagate_at_launch = true
  }
}

resource "aws_autoscaling_policy" "cpu" {
  name                   = "ASG-CPU50-KS"
  autoscaling_group_name = aws_autoscaling_group.asg.name
  policy_type            = "TargetTrackingScaling"
  target_tracking_configuration {
    predefined_metric_specification {
      predefined_metric_type = "ASGAverageCPUUtilization"
    }
    target_value = 50
  }
}

output "alb_url" { value = "http://${aws_lb.alb.dns_name}" }
output "rds_endpoint" { value = aws_db_instance.db.address }

# Recursos que AWS crea por defecto con la VPC: también llevan Name Tag con KS
resource "aws_ec2_tag" "rt_main" {
  resource_id = aws_vpc.main.main_route_table_id
  key         = "Name"
  value       = "RT-MAIN-KS"
}
resource "aws_ec2_tag" "sg_default" {
  resource_id = aws_vpc.main.default_security_group_id
  key         = "Name"
  value       = "SG-DEFAULT-KS"
}
resource "aws_ec2_tag" "nacl_default" {
  resource_id = aws_vpc.main.default_network_acl_id
  key         = "Name"
  value       = "NACL-KS"
}
