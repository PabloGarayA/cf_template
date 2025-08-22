# Infrastructure as Code - Toyota Consola

## Estructura de Carpetas

```
infrastructure/
├── main.yaml                    # Stack principal y parámetros globales
├── network/                     # Componentes de red
│   ├── vpc-nat.yaml            # VPC, subnets, NAT Gateway
│   ├── vpc-endpoints.yaml      # VPC endpoints (API Gateway, RDS, ElastiCache)
│   └── nlb.yaml                # Network Load Balancer
│
├── compute/                     # Recursos de computación
│   ├── ec2-backend.yaml        # Instancias backend con Auto Scaling
│   └── ec2-frontend.yaml       # Instancias frontend con Auto Scaling
│
├── storage/                     # Recursos de almacenamiento
│   ├── rds.yaml                # Cluster Aurora MySQL y secretos
│   └── elasticache.yaml        # Cluster ElastiCache Redis
│
└── api/                        # API Gateway y relacionados
    └── api-gateway.yaml        # API Gateway privado con VPC Link
```

## Parámetros Globales

El stack principal (`main.yaml`) define parámetros globales que se propagan a todos los stacks:

- `EnvironmentName`: Nombre del ambiente (ej: toyota-consola-dev)
- `ProjectName`: Nombre del proyecto para tagging
- `TeamName`: Nombre del equipo para tagging
- `SourceRepo`: Repositorio fuente para tagging

## Orden de Despliegue (Definido en main.yaml)

1. **Network Layer**
   - VPC con 3 subnets públicas y 3 privadas
   - NAT Gateway para acceso a internet desde subnets privadas
   - VPC Endpoints para servicios AWS (API Gateway, RDS, ElastiCache)
   - Network Load Balancer en subnets privadas

2. **API Layer**
   - API Gateway privado
   - VPC Link conectando al NLB
   - Stage name derivado del environment (ej: dev, stg, prod)

3. **Compute Layer**
   - Instancias backend en Auto Scaling Group
   - Instancias frontend en Auto Scaling Group
   - Security groups para acceso entre componentes

4. **Storage Layer**
   - Cluster Aurora MySQL con secretos en AWS Secrets Manager
   - Cluster ElastiCache Redis para caching

## Referencias entre Stacks

Los recursos se comparten entre stacks usando exports de CloudFormation:

### Network Exports
- VPC ID
- Subnet IDs (públicas y privadas)
- NLB ARN y DNS
- VPC Endpoint IDs y Security Groups

### Compute Exports
- Security Group IDs de backend y frontend
- Auto Scaling Group IDs

### Storage Exports
- RDS Endpoint y puerto
- RDS Secret ARN
- ElastiCache Endpoint y puerto

### API Gateway Exports
- API ID y Endpoint URL

## Ambientes

El stack soporta múltiples ambientes cambiando el parámetro `EnvironmentName`:
- Development: toyota-consola-dev
- Staging: toyota-consola-stg
- Production: toyota-consola-prod

## Seguridad

- Todos los recursos están en subnets privadas
- Acceso a internet vía NAT Gateway
- Comunicación entre servicios AWS vía VPC Endpoints
- Credenciales de RDS manejadas por AWS Secrets Manager
- Security groups restrictivos para cada componente

## Plan de Despliegue

### Prerequisitos
1. AWS CLI configurado con credenciales apropiadas
2. Permisos IAM para crear recursos de CloudFormation
3. Región configurada (por defecto: us-east-1)

### Paso 1: Crear Bucket S3 y Subir Templates

**IMPORTANTE:** Antes de desplegar, debes crear tu propio bucket S3 y subir los templates de CloudFormation.

1. **Editar el script de carga** - Modifica el nombre del bucket en `upload-templates.sh`:
```bash
# Editar el archivo infrastructure/upload-templates.sh
# Cambiar la línea 10:
S3_BUCKET="tu-nombre-bucket-unico"  # Reemplazar con tu nombre de bucket único
```

2. **Ejecutar el script para subir templates**:
```bash
cd infrastructure
chmod +x upload-templates.sh
./upload-templates.sh
```

Este script realizará:
- Crear el bucket S3 si no existe
- Habilitar versionamiento en el bucket
- Validar cada template YAML de CloudFormation
- Subir todos los templates al bucket S3

### Paso 2: Actualizar Referencias en main.yaml

Después de crear tu bucket, actualiza todas las referencias de TemplateURL en `main.yaml`:
```yaml
# Buscar y reemplazar todas las ocurrencias de:
https://s3.amazonaws.com/templates-cfn-arquitectura/
# Por:
https://s3.amazonaws.com/tu-nombre-bucket-unico/
```

### Paso 3: Desplegar la Infraestructura

#### Opción A: Despliegue Completo (Recomendado para primera vez)
```bash
aws cloudformation create-stack \
  --stack-name toyota-consola-infrastructure \
  --template-body file://main.yaml \
  --parameters ParameterKey=DeploymentStage,ParameterValue=ALL \
              ParameterKey=EnvironmentName,ParameterValue=toyota-consola-dev \
  --capabilities CAPABILITY_IAM CAPABILITY_NAMED_IAM \
  --on-failure ROLLBACK
```

#### Opción B: Despliegue por Etapas
Para mayor control, puedes desplegar por etapas:

1. **Solo Red**:
```bash
aws cloudformation create-stack \
  --stack-name toyota-consola-network \
  --template-body file://main.yaml \
  --parameters ParameterKey=DeploymentStage,ParameterValue=NETWORK_ONLY \
  --capabilities CAPABILITY_IAM CAPABILITY_NAMED_IAM
```

2. **Solo Seguridad**:
```bash
aws cloudformation update-stack \
  --stack-name toyota-consola-network \
  --template-body file://main.yaml \
  --parameters ParameterKey=DeploymentStage,ParameterValue=SECURITY_ONLY \
  --capabilities CAPABILITY_IAM CAPABILITY_NAMED_IAM
```

3. **Compute y Storage**:
```bash
aws cloudformation update-stack \
  --stack-name toyota-consola-network \
  --template-body file://main.yaml \
  --parameters ParameterKey=DeploymentStage,ParameterValue=COMPUTE_ONLY \
  --capabilities CAPABILITY_IAM CAPABILITY_NAMED_IAM
```

### Paso 4: Verificar el Despliegue

1. **Verificar el estado del stack**:
```bash
aws cloudformation describe-stacks \
  --stack-name toyota-consola-infrastructure \
  --query 'Stacks[0].StackStatus' \
  --output text
```

2. **Obtener los outputs del stack**:
```bash
aws cloudformation describe-stacks \
  --stack-name toyota-consola-infrastructure \
  --query 'Stacks[0].Outputs' \
  --output table
```

3. **Monitorear eventos**:
```bash
aws cloudformation describe-stack-events \
  --stack-name toyota-consola-infrastructure \
  --max-items 20
```

## Parámetros de Despliegue

### DeploymentStage
Controla qué componentes se despliegan:
- `ALL` - Despliega toda la infraestructura
- `NETWORK_ONLY` - Solo VPC, subnets y componentes de red
- `COMPUTE_ONLY` - Solo recursos de cómputo (EC2, ASG, RDS, ElastiCache)
- `SECURITY_ONLY` - Solo componentes de seguridad (WAF, Lambda Authorizer)
- `ALB_ONLY` - Solo Application Load Balancers

### Parámetros de Configuración

| Parámetro | Descripción | Valor por Defecto |
|-----------|-------------|-------------------|
| EnvironmentName | Nombre del ambiente | toyota-consola-dev |
| VpcCIDR | Rango CIDR para la VPC | 10.0.0.0/16 |
| BackendInstanceType | Tipo de instancia EC2 para backend | t3.large |
| FrontendInstanceType | Tipo de instancia EC2 para frontend | t3.medium |
| BackendMinSize | Mínimo de instancias backend | 1 |
| BackendMaxSize | Máximo de instancias backend | 3 |
| FrontendMinSize | Mínimo de instancias frontend | 1 |
| FrontendMaxSize | Máximo de instancias frontend | 3 |

## Comandos de Gestión

### Actualizar Stack
```bash
aws cloudformation update-stack \
  --stack-name toyota-consola-infrastructure \
  --template-body file://main.yaml \
  --parameters ParameterKey=DeploymentStage,ParameterValue=ALL \
  --capabilities CAPABILITY_IAM CAPABILITY_NAMED_IAM
```

### Eliminar Stack
```bash
# ADVERTENCIA: Esto eliminará todos los recursos
aws cloudformation delete-stack \
  --stack-name toyota-consola-infrastructure
```

### Validar Templates Localmente
```bash
# Validar el template principal
aws cloudformation validate-template \
  --template-body file://main.yaml

# Validar todos los templates
for template in $(find . -name "*.yaml"); do
  echo "Validando: $template"
  aws cloudformation validate-template --template-body file://$template
done
```

## Troubleshooting

### Error: El bucket S3 no existe
Asegúrate de haber ejecutado el script `upload-templates.sh` y que el bucket fue creado exitosamente.

### Error: Template validation failed
Verifica que todos los templates YAML estén correctamente formateados ejecutando la validación local.

### Error: Stack rollback
Revisa los eventos del stack para identificar el recurso que falló:
```bash
aws cloudformation describe-stack-events \
  --stack-name toyota-consola-infrastructure \
  --query 'StackEvents[?ResourceStatus==`CREATE_FAILED`]'
```

### Error: Insufficient permissions
Asegúrate de que tu usuario/rol IAM tenga los permisos necesarios para crear todos los recursos (VPC, EC2, RDS, etc.)
