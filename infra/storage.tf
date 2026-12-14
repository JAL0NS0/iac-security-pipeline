# Tres buckets creados con el mismo modulo: datos, logs de acceso y replica.
# Los nombres se pasan como texto para evitar dependencias circulares.
locals {
  bucket_datos   = "galileo-demo-datos"
  bucket_logs    = "galileo-demo-logs"
  bucket_replica = "galileo-demo-replica"
}

data "aws_iam_policy_document" "replicacion_asume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["s3.amazonaws.com"]
    }
  }
}

data "aws_iam_policy_document" "replicacion" {
  statement {
    actions   = ["s3:GetReplicationConfiguration", "s3:ListBucket"]
    resources = ["arn:aws:s3:::${local.bucket_datos}"]
  }
  statement {
    actions   = ["s3:GetObjectVersionForReplication", "s3:GetObjectVersionAcl"]
    resources = ["arn:aws:s3:::${local.bucket_datos}/*"]
  }
  statement {
    actions   = ["s3:ReplicateObject", "s3:ReplicateDelete"]
    resources = ["arn:aws:s3:::${local.bucket_replica}/*"]
  }
}

resource "aws_iam_role" "replicacion" {
  name               = "s3-replicacion"
  assume_role_policy = data.aws_iam_policy_document.replicacion_asume.json
}

resource "aws_iam_role_policy" "replicacion" {
  name   = "s3-replicacion"
  role   = aws_iam_role.replicacion.id
  policy = data.aws_iam_policy_document.replicacion.json
}

module "datos" {
  source              = "./modules/bucket_seguro"
  nombre              = local.bucket_datos
  bucket_logs         = local.bucket_logs
  replica_arn         = "arn:aws:s3:::${local.bucket_replica}"
  rol_replicacion_arn = aws_iam_role.replicacion.arn
}

module "logs" {
  source              = "./modules/bucket_seguro"
  nombre              = local.bucket_logs
  bucket_logs         = local.bucket_replica
  replica_arn         = "arn:aws:s3:::${local.bucket_replica}"
  rol_replicacion_arn = aws_iam_role.replicacion.arn
}

module "replica" {
  source              = "./modules/bucket_seguro"
  providers           = { aws = aws.replica }
  nombre              = local.bucket_replica
  bucket_logs         = local.bucket_logs
  replica_arn         = "arn:aws:s3:::${local.bucket_datos}"
  rol_replicacion_arn = aws_iam_role.replicacion.arn
}
