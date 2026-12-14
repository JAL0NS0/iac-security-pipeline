provider "aws" {
  region = "us-east-1"
}

# Region distinta para la replicacion de S3
provider "aws" {
  alias  = "replica"
  region = "us-west-2"
}

variable "admin_cidr" {
  type        = string
  description = "Rango desde el que se permite administrar por SSH (VPN corporativa)"
  default     = "10.10.0.0/24"
}

resource "aws_security_group" "web" {
  name        = "web"
  description = "Acceso al servidor web"

  ingress {
    description = "SSH solo desde la VPN"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = [var.admin_cidr]
  }
}

data "aws_iam_policy_document" "ec2_asume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "web" {
  name               = "web-role"
  assume_role_policy = data.aws_iam_policy_document.ec2_asume.json
}

resource "aws_iam_instance_profile" "web" {
  name = "web-profile"
  role = aws_iam_role.web.name
}

resource "aws_instance" "web" {
  ami                    = "ami-0abcdef1234567890"
  instance_type          = "t3.micro"
  vpc_security_group_ids = [aws_security_group.web.id]
  iam_instance_profile   = aws_iam_instance_profile.web.name
  monitoring             = true
  ebs_optimized          = true

  metadata_options {
    http_endpoint = "enabled"
    http_tokens   = "required" # IMDSv2
  }

  root_block_device {
    encrypted = true
  }
}

resource "aws_db_instance" "db" {
  identifier          = "demo-db"
  engine              = "postgres"
  instance_class      = "db.t3.micro"
  allocated_storage   = 20
  username            = "admin"
  password            = "SuperSecreta123"
  publicly_accessible = true
  storage_encrypted   = false
  skip_final_snapshot = true
}
