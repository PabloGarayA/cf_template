#!/bin/bash

# Colores para mensajes
GREEN='\033[0;32m'
RED='\033[0;31m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Bucket S3 destino
S3_BUCKET="templates-cfn-arquitectura"
AWS_REGION="us-east-1"

# Función para validar template de CloudFormation
validate_template() {
    local template_file=$1
    echo -e "${YELLOW}Validando template: ${template_file}${NC}"
    if aws cloudformation validate-template --template-body file://${template_file} > /dev/null 2>&1; then
        echo -e "${GREEN}✓ Template válido: ${template_file}${NC}"
        return 0
    else
        echo -e "${RED}✗ Error en template: ${template_file}${NC}"
        return 1
    fi
}

# Función para subir archivo a S3
upload_to_s3() {
    local file=$1
    local filename=$(basename ${file})
    echo -e "${YELLOW}Subiendo: ${filename} a s3://${S3_BUCKET}/${NC}"
    if aws s3 cp ${file} s3://${S3_BUCKET}/${filename} --acl bucket-owner-full-control; then
        echo -e "${GREEN}✓ Subido exitosamente: ${filename}${NC}"
        return 0
    else
        echo -e "${RED}✗ Error al subir: ${filename}${NC}"
        return 1
    fi
}

# Función para crear el bucket si no existe
create_bucket_if_not_exists() {
    echo -e "${YELLOW}Verificando bucket S3: ${S3_BUCKET}${NC}"
    if ! aws s3 ls "s3://${S3_BUCKET}" > /dev/null 2>&1; then
        echo -e "${YELLOW}El bucket no existe. Intentando crearlo...${NC}"
        if aws s3api create-bucket \
            --bucket ${S3_BUCKET} \
            --region ${AWS_REGION} \
            --create-bucket-configuration LocationConstraint=${AWS_REGION}; then
            echo -e "${GREEN}✓ Bucket creado exitosamente${NC}"
            
            # Habilitar versionamiento en el bucket
            echo -e "${YELLOW}Habilitando versionamiento...${NC}"
            if aws s3api put-bucket-versioning \
                --bucket ${S3_BUCKET} \
                --versioning-configuration Status=Enabled; then
                echo -e "${GREEN}✓ Versionamiento habilitado${NC}"
            else
                echo -e "${RED}✗ Error al habilitar versionamiento${NC}"
                return 1
            fi
        else
            echo -e "${RED}✗ Error al crear el bucket${NC}"
            return 1
        fi
    else
        echo -e "${GREEN}✓ El bucket ya existe${NC}"
    fi
    return 0
}

# Crear bucket si no existe
if ! create_bucket_if_not_exists; then
    echo -e "${RED}Error: No se pudo asegurar la existencia del bucket${NC}"
    exit 1
fi

# Contador de archivos
total_files=0
successful_uploads=0

# Crear archivo temporal
temp_file=$(mktemp)
find . -type f -name "*.yaml" > "$temp_file"

# Procesar cada template
while IFS= read -r template; do
    ((total_files++))
    
    # Validar el template
    if validate_template "${template}"; then
        # Subir el template a S3
        if upload_to_s3 "${template}"; then
            ((successful_uploads++))
        fi
    fi
done < "$temp_file"

# Limpiar archivo temporal
rm -f "$temp_file"

# Resumen final
echo -e "\n${GREEN}=== Resumen de la operación ===${NC}"
echo -e "Total de archivos procesados: ${total_files}"
echo -e "Subidos exitosamente: ${successful_uploads}"
if [ ${successful_uploads} -ne ${total_files} ]; then
    echo -e "${RED}Algunos archivos no se pudieron subir. Revisa los errores anteriores.${NC}"
    exit 1
else
    echo -e "${GREEN}Todos los archivos fueron subidos exitosamente.${NC}"
fi
