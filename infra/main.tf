provider "aws" {
  region = "us-east-1"
}

# Region distinta para la replicacion de S3
provider "aws" {
  alias  = "replica"
  region = "us-west-2"
}

resource "aws_security_group" "web" {
  name        = "web"
  description = "Acceso al servidor web"

  ingress {
    description = "SSH desde cualquier lugar"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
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
