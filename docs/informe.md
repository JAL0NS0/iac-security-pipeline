# Tarea 4 – Análisis de seguridad IaC en el pipeline

**Integrante:** Joaquin Marroquin, carné 20004254 (trabajo individual)

**Repositorio:** https://github.com/JAL0NS0/iac-security-pipeline

**Uso de IA:** se usó Claude Code como apoyo para armar el repositorio (workflow, remediaciones, política) y el borrador de este informe. Los resultados se ejecutaron con las herramientas reales (Checkov 3.4.5, ansible-lint 26.11.0 en un contenedor Linux) y los integrantes los revisaron.

El proyecto parte de los archivos de práctica de la guía del curso (Terraform, Ansible y Dockerfile con errores intencionales). No se despliega nada; la contraseña `SuperSecreta123` es ficticia.

## 1. Línea base (local)

Comandos: `checkov -d infra`, `checkov -d ansible`, `checkov -f docker/Dockerfile --framework dockerfile`, `checkov -d infra --framework secrets` y `ansible-lint --profile production ansible/`. Salida completa en `docs/linea-base-checkov.txt`.

| Tipo de archivo | Herramienta | Pasan | Fallan |
|---|---|---|---|
| Terraform (`infra/`) | Checkov | 15 | 24 (25 con la política propia) |
| Ansible (`ansible/`) | Checkov | 4 | 2 |
| Ansible (`ansible/`) | ansible-lint production | – | 19 |
| Dockerfile (`docker/`) | Checkov | 25 | 5 |
| Secretos | Checkov | 0 | 1 |

### 5 hallazgos más graves

| # | ID | Recurso | Riesgo real |
|---|---|---|---|
| 1 | CKV_AWS_24 | `aws_security_group.web` | SSH (22) abierto a 0.0.0.0/0: cualquiera en Internet puede intentar fuerza bruta o explotar sshd. |
| 2 | CKV_AWS_17 | `aws_db_instance.db` | La base de datos tiene IP pública: se puede intentar conectar directo desde Internet. |
| 3 | CKV_AWS_53/54/55/56 | `aws_s3_bucket_public_access_block.datos` | El bucket de datos no bloquea el acceso público: una ACL o política mal puesta expone los datos a todo Internet. |
| 4 | CKV_SECRET_6 | `main.tf` y `Dockerfile` | Contraseña de la base en texto plano en el código y en `ENV` de la imagen: quien lea el repo o la imagen la obtiene. |
| 5 | CKV_ANSIBLE_1/2 | tareas `uri` y `get_url` | `validate_certs` desactivado: un atacante en la red (MITM) puede servir un script falso, que luego se ejecuta con `become`. |

**Evidencia:**

![Línea base de Checkov por tipo de archivo](capturas/01-base-checkov.png)

![Línea base de ansible-lint, perfil production](capturas/02-base-ansible-lint.png)

Otros relevantes: CKV_AWS_16 (RDS sin cifrar), CKV_DOCKER_3 (contenedor como root), CKV_DOCKER_1 (puerto 22 expuesto), `no-changed-when` y `package-latest` de ansible-lint.

## 2. Diseño del pipeline

Archivo `.github/workflows/iac-security.yml`, job **Escaneo IaC**.

- **Cuándo:** en cada `pull_request` y en cada `push` a `main`.
- **Qué escanea:** Terraform (`infra/`), Ansible (`ansible/`), Dockerfile (`docker/`) y la política propia (`politicas/`).
- **Reporte (no bloquea):** Checkov con `--soft-fail` genera SARIF y se sube a Code Scanning (`if: always()`).
- **Gates (bloquean):** Checkov sin `--soft-fail`, `ansible-playbook --syntax-check` y `ansible-lint --profile production`. Un código de salida distinto de 0 falla el job y, con la protección de rama, impide el merge.
- **Versiones fijas:** `checkov==3.4.5 ansible-core==2.22.0 ansible-lint==26.11.0`. Así el escaneo es reproducible: una versión nueva con reglas nuevas no rompe de un día para otro PRs que no tienen nada que ver, y las actualizaciones se hacen a propósito, en su propio PR. También reduce el riesgo de que un paquete nuevo comprometido se ejecute en el CI.
- **Protección de `main`:** PR obligatorio y status check requerido «Escaneo IaC».

Ejecución del pipeline sobre la línea base en `main`: los pasos de reporte terminan bien y **Gate Checkov** falla, como se espera.

![Ejecución en rojo sobre la línea base](capturas/03-actions-rojo.png)

## 3. Evidencia del gate

PR bloqueado (cerrado sin fusionar): https://github.com/JAL0NS0/iac-security-pipeline/pull/2. La rama `demo/ssh-abierto` cambia `admin_cidr` a `0.0.0.0/0`, lo que abre SSH al mundo.

**Protección de la rama `main`** (ruleset «Proteger main»): exige PR y el status check **Escaneo IaC**, sin lista de bypass.

![Ruleset de main activo](capturas/06-ruleset-main.png)

![Reglas del ruleset: PR obligatorio y check Escaneo IaC requerido](capturas/06b-ruleset-reglas.png)

**El PR queda bloqueado:** el check **Escaneo IaC** falla (marcado como *Required*) y el botón de merge está deshabilitado.

![PR bloqueado por el check requerido](capturas/07-pr-bloqueado.png)

El paso **Gate Checkov** falla con `CKV_AWS_24` (SSH abierto a 0.0.0.0/0) y el proceso termina con código de salida 1.

![Log del gate con CKV_AWS_24](capturas/08-job-rojo-ssh.png)

## 4. Evidencia SARIF

El paso «Publicar en Code Scanning» sube el SARIF de Checkov. Los hallazgos aparecen en Security → Code scanning, categoría `checkov`.

![Code scanning con los hallazgos de Checkov](capturas/04-code-scanning.png)

Nota: Checkov incluye en el SARIF también el hallazgo de la excepción documentada (Multi-AZ, sección 6). Por eso en el PR de remediación aparece como alerta nueva, aunque no bloquea el merge: el gate usa el código de salida de Checkov, y ahí esa regla figura como omitida.

## 5. Remediación

PR de corrección (fusionado, job en verde): https://github.com/JAL0NS0/iac-security-pipeline/pull/1. Un commit por tipo de corrección.

![PR de remediación con todos los checks en verde](capturas/05-pr-remediacion.png)

![Commits del PR, uno por tipo de corrección](capturas/05b-pr-commits.png)

| ID | Recurso | Cambio aplicado | Resultado |
|---|---|---|---|
| CKV_AWS_53/54/55/56, CKV2_AWS_6 | bucket S3 | Bloqueo de acceso público en `true` (módulo `bucket_seguro`) | Pasa |
| CKV_AWS_21 | bucket S3 | Versionado habilitado | Pasa |
| CKV_AWS_145 | bucket S3 | Cifrado con KMS (clave con rotación) | Pasa |
| CKV_AWS_18 | bucket S3 | Logs de acceso a un bucket de logs | Pasa |
| CKV2_AWS_61, CKV2_AWS_62, CKV_AWS_144 | bucket S3 | Ciclo de vida, notificaciones de eventos y replicación entre regiones | Pasa |
| CKV_AWS_24 | `aws_security_group.web` | SSH solo desde `var.admin_cidr` (VPN) | Pasa |
| CKV2_AWS_5 | `aws_security_group.web` | Se asocia a una instancia EC2 | Pasa |
| CKV_AWS_17 | `aws_db_instance.db` | `publicly_accessible = false` | Pasa |
| CKV_AWS_16 | `aws_db_instance.db` | `storage_encrypted = true` | Pasa |
| CKV_AWS_226, 293, 161, 129, 118, 353, 354, CKV2_AWS_30, 60, 69 | `aws_db_instance.db` | Upgrades menores, deletion protection, IAM auth, logs, monitoreo, Performance Insights con KMS, TLS forzado | Pasa |
| CKV2_CURSO_1 (política propia) | `aws_db_instance.db` | `backup_retention_period = 7` | Pasa |
| CKV_SECRET_6 | `aws_db_instance.db` | La contraseña pasa a `var.db_password` (sensible) | Pasa |
| CKV_ANSIBLE_1 / 2 | tareas `uri` y `get_url` | `validate_certs: true` | Pasa |
| ansible-lint (19 fallas) | `ansible/site.yml` | Nombres del play y tareas, FQCN, `state: present`, `command`+`changed_when`, modo `0644` | 0 fallas |
| CKV_DOCKER_1/2/3/4/7 | `docker/Dockerfile` | Sin puerto 22, HEALTHCHECK, `USER` no root, `COPY`, imagen `python:3.13-slim` | Pasa |
| CKV_SECRET_6 | `docker/Dockerfile` | Se elimina `ENV DB_PASSWORD` | Pasa |

Resultado final (Linux, versiones fijas del pipeline): Checkov con 0 fallas y 1 omitida (la excepción de la sección 6), `ansible-playbook --syntax-check` correcto y `ansible-lint --profile production` en verde.

![Resultado final en Linux: Checkov, syntax-check, ansible-lint y política propia](capturas/09-final-local.png)

Lista de PR: el de remediación fusionado (job en verde) y el de bloqueo cerrado sin fusionar.

![PR cerrados: remediación fusionada y demo sin fusionar](capturas/10-lista-prs.png)

## 6. Excepción documentada

En `infra/rds.tf`:

```hcl
# checkov:skip=CKV_AWS_157: EXC-2026-001 | Aprobado por: Lider de Infraestructura (ticket SEC-142) | Vence: 2027-03-31 | Entorno de desarrollo, Multi-AZ duplica el costo; riesgo de disponibilidad, no de confidencialidad
```

- **Por qué es aceptable:** CKV_AWS_157 (Multi-AZ) afecta la disponibilidad, no la confidencialidad ni la integridad. Es un entorno de práctica sin SLA y Multi-AZ duplicaría el costo. El resto de protecciones (cifrado, red privada, respaldos de 7 días) sí se aplican.
- **Quién debe aprobarla:** el responsable de infraestructura/plataforma, con visto bueno del responsable de seguridad. Se reevalúa al vencer (2027-03-31) o antes si el entorno pasa a producción.
- Checkov no hace cumplir la fecha de vencimiento (ver conclusiones).
- La referencia `EXC-2026-001`, el ticket `SEC-142` y el aprobador son simulados para esta práctica: no hay una organización real que apruebe la excepción.

## 7. Política propia

`politicas/respaldos.yaml`: regla de la organización, toda base de datos debe conservar respaldos al menos 7 días.

```yaml
metadata:
  id: "CKV2_CURSO_1"
  name: "Las bases de datos deben guardar respaldos al menos 7 dias"
  category: "BACKUP_AND_RECOVERY"
definition:
  cond_type: "attribute"
  resource_types:
    - "aws_db_instance"
  attribute: "backup_retention_period"
  operator: "greater_than_or_equal"
  value: 7
```

Integrada en el pipeline con `--external-checks-dir politicas`.

- **Falla:** `politicas/ejemplos/falla/db.tf` (1 día de respaldo) → `Failed checks: 1`. También falló sobre la línea base (sin `backup_retention_period`).
- **Pasa:** `politicas/ejemplos/pasa/db.tf` (7 días) → `Passed checks: 1`, y `infra/` tras la remediación.

El resultado de ambos casos se ve en la última captura de la sección 5 (bloques «Politica (falla)» y «Politica (pasa)»).

Comando: `checkov -d politicas/ejemplos/falla --external-checks-dir politicas --check CKV2_CURSO_1 --compact`.

## 8. Conclusiones: qué no detectaron las herramientas

- Checkov analiza configuración estática; no ve el estado real en la nube (drift, recursos creados a mano). _Cobertura:_ `terraform plan` programado y AWS Config.
- La contraseña en `ENV` del Dockerfile no la marcó el escaneo de Dockerfile, solo el escáner de secretos. Una sola herramienta no basta. _Cobertura:_ un escáner de secretos dedicado (gitleaks/trufflehog) en el pipeline y gestor de secretos.
- El playbook ejecuta un script descargado de Internet (`bash /tmp/config.sh`). Aunque ahora se valide TLS, ninguna herramienta evalúa si el contenido es confiable. _Cobertura:_ verificar checksum o firma y alojarlo en un repositorio propio.
- CVE de la imagen base y de las dependencias. _Cobertura:_ Trivy/Grype y Dependabot.
- Las excepciones `checkov:skip` no vencen solas. _Cobertura:_ un paso de CI que falle si la fecha `Vence:` ya pasó.
- El valor por defecto de `admin_cidr` no demuestra que el valor real en producción sea seguro. _Cobertura:_ escanear el plan de Terraform y revisar las variables por entorno.
