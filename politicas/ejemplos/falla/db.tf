# Debe FALLAR CKV2_CURSO_1: respaldos de solo 1 dia
resource "aws_db_instance" "sin_respaldos" {
  identifier              = "falla"
  engine                  = "postgres"
  instance_class          = "db.t3.micro"
  allocated_storage       = 20
  backup_retention_period = 1
}
