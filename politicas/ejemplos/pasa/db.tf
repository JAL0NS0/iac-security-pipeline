# Debe PASAR CKV2_CURSO_1: respaldos de 7 dias
resource "aws_db_instance" "con_respaldos" {
  identifier              = "pasa"
  engine                  = "postgres"
  instance_class          = "db.t3.micro"
  allocated_storage       = 20
  backup_retention_period = 7
}
