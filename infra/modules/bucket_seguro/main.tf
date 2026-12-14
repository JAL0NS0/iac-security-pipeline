# Bucket S3 con las practicas de seguridad que exige Checkov.
variable "nombre" {
  type = string
}

variable "bucket_logs" {
  type        = string
  description = "Nombre del bucket que recibe los logs de acceso"
}

variable "replica_arn" {
  type        = string
  description = "ARN del bucket destino de la replicacion"
}

variable "rol_replicacion_arn" {
  type = string
}

data "aws_caller_identity" "actual" {}

data "aws_iam_policy_document" "clave" {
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
      identifiers = ["arn:aws:iam::${data.aws_caller_identity.actual.account_id}:root"]
    }
    condition {
      test     = "StringEquals"
      variable = "kms:CallerAccount"
      values   = [data.aws_caller_identity.actual.account_id]
    }
  }
}

resource "aws_kms_key" "this" {
  description         = "Cifrado del bucket ${var.nombre}"
  enable_key_rotation = true
  policy              = data.aws_iam_policy_document.clave.json
}

resource "aws_s3_bucket" "this" {
  bucket = var.nombre
}

resource "aws_s3_bucket_public_access_block" "this" {
  bucket                  = aws_s3_bucket.this.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_versioning" "this" {
  bucket = aws_s3_bucket.this.id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "this" {
  bucket = aws_s3_bucket.this.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm     = "aws:kms"
      kms_master_key_id = aws_kms_key.this.arn
    }
  }
}

resource "aws_s3_bucket_logging" "this" {
  bucket        = aws_s3_bucket.this.id
  target_bucket = var.bucket_logs
  target_prefix = "${var.nombre}/"
}

resource "aws_s3_bucket_lifecycle_configuration" "this" {
  bucket = aws_s3_bucket.this.id
  rule {
    id     = "limpieza"
    status = "Enabled"
    filter {}
    abort_incomplete_multipart_upload {
      days_after_initiation = 7
    }
    noncurrent_version_expiration {
      noncurrent_days = 90
    }
  }
}

resource "aws_sns_topic" "eventos" {
  name              = "${var.nombre}-eventos"
  kms_master_key_id = aws_kms_key.this.id
}

resource "aws_s3_bucket_notification" "this" {
  bucket = aws_s3_bucket.this.id
  topic {
    topic_arn = aws_sns_topic.eventos.arn
    events    = ["s3:ObjectRemoved:*"]
  }
}

resource "aws_s3_bucket_replication_configuration" "this" {
  depends_on = [aws_s3_bucket_versioning.this]
  role       = var.rol_replicacion_arn
  bucket     = aws_s3_bucket.this.id
  rule {
    id     = "replicar"
    status = "Enabled"
    filter {}
    delete_marker_replication {
      status = "Enabled"
    }
    destination {
      bucket = var.replica_arn
    }
  }
}

output "arn" {
  value = aws_s3_bucket.this.arn
}
