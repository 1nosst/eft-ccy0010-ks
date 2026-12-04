# CloudShop KS — Arquitectura web de 3 capas en AWS

Evaluación Final Transversal · **CCY0010 Soluciones Cloud** · Kevin Salvatierra (iniciales **KS**)

Sitio web desplegado en AWS Academy Learner Lab (us-east-1) sobre una arquitectura de 3 capas en **2 zonas de disponibilidad**, definida como código con Terraform.

![Diagrama de arquitectura](docs/diagrama-arquitectura-eft-ks.png)

## Arquitectura

| Capa | Servicio | Recurso (Name Tag) |
|---|---|---|
| Red | VPC 10.30.0.0/16, 2 subredes públicas + 2 privadas, IGW, tablas de rutas | `VPC-KS`, `SUBNET-PUB-A/B-KS`, `SUBNET-PRIV-A/B-KS`, `IGW-KS`, `RT-PUB-KS`, `RT-PRIV-KS` |
| Presentación | Application Load Balancer + Target Group (health check `/health.php`) | `ALB-KS`, `TG-KS` |
| Aplicación | EC2 t3.micro (Apache + PHP) en Auto Scaling Group 2–4, target tracking CPU 50% | `LT-KS`, `ASG-KS`, `EC2-WEB-KS` |
| Datos | RDS MySQL db.t3.micro **Multi-AZ**, subredes privadas, backups 7 días | `RDS-KS`, `DBSUBNET-KS` |
| Estáticos | S3 con política de solo lectura (`s3:GetObject`) y versioning | `S3-KS` |
| Seguridad | Security Groups encadenados (menor privilegio) | `ALB-SG-KS` → `WEB-SG-KS` → `RDS-SG-KS` |

**Flujo:** Usuario → IGW-KS → ALB-KS:80 → EC2 sana (TG-KS) → RDS-KS:3306. Las imágenes y el CSS se cargan desde S3.

## Estructura

```
main.tf                    # VPC, SG, RDS Multi-AZ, Launch Template, ALB, TG, ASG
terraform.tfvars.example   # variables (copiar a terraform.tfvars)
web/user_data.sh           # instala Apache+PHP y despliega el sitio en cada EC2
s3/                        # recursos estáticos + configurar-s3.sh
docs/                      # diagrama, informe PDF y capturas de evidencia
```

## Despliegue

```bash
# 1. Bucket S3 de recursos estáticos
cd s3 && bash configurar-s3.sh && cd ..
# 2. Infraestructura
cp terraform.tfvars.example terraform.tfvars   # completar valores
terraform init
terraform apply
# Salida: alb_url = http://ALB-KS-xxxx.us-east-1.elb.amazonaws.com
```

Para eliminar todo: `terraform destroy` y vaciar/borrar el bucket S3.

## Evidencias

Ver [`docs/evidencias`](docs/evidencias) y el informe técnico [`docs/Informe_EFT_CCY0010_KS.pdf`](docs/Informe_EFT_CCY0010_KS.pdf).
