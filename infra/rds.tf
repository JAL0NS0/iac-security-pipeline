variable "db_password" {
  type        = string
  sensitive   = true
  description = "Contrasena de la base de datos; se entrega por variable de entorno o gestor de secretos"
}

data "aws_caller_identity" "rds" {}

data "aws_iam_policy_document" "rds_clave" {
  statement {
    sid = "UsoDeLaClave"
    actions = [
      "kms:Encrypt",
      "kms:Decrypt",
      "kms:GenerateDataKey*",
      "kms:DescribeKey",
    ]
    resources = ["*"]
    principals {
      type        = "AWS"
      identifiers = ["arn:aws:iam::${data.aws_caller_identity.rds.account_id}:root"]
    }
    condition {
      test     = "StringEquals"
      variable = "kms:CallerAccount"
      values   = [data.aws_caller_identity.rds.account_id]
    }
  }
}

resource "aws_kms_key" "rds" {
  description         = "Performance Insights de RDS"
  enable_key_rotation = true
  policy              = data.aws_iam_policy_document.rds_clave.json
}

resource "aws_db_parameter_group" "db" {
  name   = "demo-db-pg"
  family = "postgres16"

  parameter {
    name  = "log_statement"
    value = "all"
  }

  parameter {
    name  = "log_min_duration_statement"
    value = "1000"
  }

  parameter {
    name         = "rds.force_ssl"
    value        = "1"
    apply_method = "pending-reboot"
  }
}

data "aws_iam_policy_document" "rds_monitoreo_asume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["monitoring.rds.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "rds_monitoreo" {
  name               = "rds-monitoreo"
  assume_role_policy = data.aws_iam_policy_document.rds_monitoreo_asume.json
}

resource "aws_iam_role_policy_attachment" "rds_monitoreo" {
  role       = aws_iam_role.rds_monitoreo.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonRDSEnhancedMonitoringRole"
}

resource "aws_db_instance" "db" {
  # checkov:skip=CKV_AWS_157: EXC-2026-001 | Aprobado por: Lider de Infraestructura (ticket SEC-142) | Vence: 2027-03-31 | Entorno de desarrollo, Multi-AZ duplica el costo; riesgo de disponibilidad, no de confidencialidad
  identifier        = "demo-db"
  engine            = "postgres"
  engine_version    = "16.3"
  instance_class    = "db.t3.micro"
  allocated_storage = 20
  username          = "admin"
  password          = var.db_password

  publicly_accessible                 = false
  storage_encrypted                   = true
  deletion_protection                 = true
  auto_minor_version_upgrade          = true
  iam_database_authentication_enabled = true
  copy_tags_to_snapshot               = true
  backup_retention_period             = 7
  parameter_group_name                = aws_db_parameter_group.db.name
  enabled_cloudwatch_logs_exports     = ["postgresql", "upgrade"]
  monitoring_interval                 = 60
  monitoring_role_arn                 = aws_iam_role.rds_monitoreo.arn
  performance_insights_enabled        = true
  performance_insights_kms_key_id     = aws_kms_key.rds.arn
  skip_final_snapshot                 = true
}
