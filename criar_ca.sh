#!/bin/bash
# Script para Criação de Certificados SSL/TLS para OCS Inventory
# Gera CA, certificados e chaves necessárias para hardening
# Autor: Pedro Nelson
# Uso: executar como root

# Função para exibir banner
show_banner() {
    clear
    echo "================================================================"
    echo "        SSL/TLS CERTIFICATE GENERATION FOR OCS                  "
    echo "================================================================"
    echo "  Autor: Pedro Nelson"
    echo "  Host:  $(hostname -f)"
    echo "  Data:  $(date '+%d/%m/%Y %H:%M:%S')"
    echo "================================================================"
    echo
}

# Cores para output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

# Verificar se é root
if [[ $EUID -ne 0 ]]; then
    echo -e "${RED}Este script deve ser executado como root.${NC}"
    exit 1
fi

# Verificar se dialog está instalado
if ! command -v dialog &> /dev/null; then
    apt update && apt install -y dialog
fi

# Variáveis globais
CERT_DIR="/etc/ssl/private"
CA_DIR="/etc/ssl/ca"
DAYS_VALIDITY="365"
KEY_SIZE="2048"
DOMAIN_NAME=""
COUNTRY="BR"
STATE="BAHIA"
CITY="LAURO DE FREITAS"
ORGANIZATION="Pedro Nelson"
OU="IT Security"
EMAIL="admin@nelsonsecurity.net"

# Função para exibir mensagem
msgbox() {
    dialog --msgbox "$1" 0 0
}

# Função para perguntar texto
inputbox() {
    local title="$1" prompt="$2" default="$3" var_name="$4"
    local result
    result=$(dialog --stdout --title "$title" --inputbox "$prompt" 0 0 "$default")
    if [ $? -eq 0 ]; then
        eval "$var_name='$result'"
    else
        return 1
    fi
}

# Função para perguntar sim/não
yesno() {
    dialog --yesno "$1" 0 0
    return $?
}

# Função para coletar dados
collect_data() {
    inputbox "Certificados SSL" "Digite o FQDN/Domain (ex: ocs.nelsonsecurity.net):" "ocs.nelsonsecurity.net" DOMAIN_NAME || return 1
    
    inputbox "Certificados SSL" "País (2 letras, ex: BR):" "$COUNTRY" COUNTRY || return 1
    
    inputbox "Certificados SSL" "Estado/Província (ex: MINAS_GERAIS):" "$STATE" STATE || return 1
    
    inputbox "Certificados SSL" "Cidade (ex: Belo Horizonte):" "$CITY" CITY || return 1
    
    inputbox "Certificados SSL" "Organização (ex: Pedro Nelson):" "$ORGANIZATION" ORGANIZATION || return 1
    
    inputbox "Certificados SSL" "Unidade Organizacional (ex: IT Security):" "$OU" OU || return 1
    
    inputbox "Certificados SSL" "Email para contato:" "$EMAIL" EMAIL || return 1
    
    inputbox "Validação" "Dias de validade do certificado (ex: 365):" "$DAYS_VALIDITY" DAYS_VALIDITY || return 1
    
    return 0
}

# Criar diretórios necessários
create_dirs() {
    dialog --infobox "Criando diretórios de certificados..." 0 0
    mkdir -p "$CERT_DIR"
    mkdir -p "$CA_DIR"
    chmod 700 "$CERT_DIR"
    chmod 700 "$CA_DIR"
    sleep 1
}

# Gerar CA privada (auto-assinada)
generate_ca() {
    if yesno "Deseja gerar uma nova Autoridade de Certificação (CA) privada?\n\nIsso criará um certificado auto-assinado raiz."; then
        dialog --infobox "Gerando CA privada (RSA-$KEY_SIZE bits)..." 0 0
        
        ca_key="$CA_DIR/ca-key.pem"
        ca_cert="$CA_DIR/ca-cert.pem"
        
        # Gerar chave privada da CA
        openssl genrsa -out "$ca_key" $KEY_SIZE 2>/dev/null
        if [ $? -ne 0 ]; then
            msgbox "Erro ao gerar chave privada da CA."
            return 1
        fi
        
        chmod 400 "$ca_key"
        
        # Gerar certificado auto-assinado da CA
        openssl req -new -x509 -days $DAYS_VALIDITY \
            -key "$ca_key" \
            -out "$ca_cert" \
            -subj "/C=$COUNTRY/ST=$STATE/L=$CITY/O=$ORGANIZATION/OU=$OU/CN=Pedro-Nelson-CA/emailAddress=$EMAIL" \
            2>/dev/null
        
        if [ $? -ne 0 ]; then
            msgbox "Erro ao gerar certificado da CA."
            return 1
        fi
        
        chmod 444 "$ca_cert"
        msgbox "CA criada com sucesso!\n\nArquivos:\n- Chave privada: $ca_key\n- Certificado: $ca_cert"
        return 0
    else
        msgbox "CA privada não foi gerada."
        return 1
    fi
}

# Gerar CSR (Certificate Signing Request)
generate_csr() {
    dialog --infobox "Gerando solicitação de assinatura de certificado (CSR)..." 0 0
    
    local csr_file="$CERT_DIR/${DOMAIN_NAME}.csr"
    local key_file="$CERT_DIR/${DOMAIN_NAME}-key.pem"
    
    # Gerar chave privada do servidor
    openssl genrsa -out "$key_file" $KEY_SIZE 2>/dev/null
    if [ $? -ne 0 ]; then
        msgbox "Erro ao gerar chave privada do servidor."
        return 1
    fi
    
    chmod 400 "$key_file"
    
    # Gerar CSR
    openssl req -new \
        -key "$key_file" \
        -out "$csr_file" \
        -subj "/C=$COUNTRY/ST=$STATE/L=$CITY/O=$ORGANIZATION/OU=$OU/CN=$DOMAIN_NAME/emailAddress=$EMAIL" \
        2>/dev/null
    
    if [ $? -ne 0 ]; then
        msgbox "Erro ao gerar CSR."
        return 1
    fi
    
    msgbox "CSR gerado com sucesso!\n\nArquivos:\n- Chave privada: $key_file\n- Requisição: $csr_file"
    return 0
}

# Gerar certificado auto-assinado
generate_self_signed() {
    dialog --infobox "Gerando certificado auto-assinado..." 0 0
    
    local cert_file="$CERT_DIR/${DOMAIN_NAME}-cert.pem"
    local key_file="$CERT_DIR/${DOMAIN_NAME}-key.pem"
    
    # Se a chave não existe, criar
    if [ ! -f "$key_file" ]; then
        openssl genrsa -out "$key_file" $KEY_SIZE 2>/dev/null
        chmod 400 "$key_file"
    fi
    
    # Gerar certificado auto-assinado
    openssl req -new -x509 -days $DAYS_VALIDITY \
        -key "$key_file" \
        -out "$cert_file" \
        -subj "/C=$COUNTRY/ST=$STATE/L=$CITY/O=$ORGANIZATION/OU=$OU/CN=$DOMAIN_NAME/emailAddress=$EMAIL" \
        2>/dev/null
    
    if [ $? -ne 0 ]; then
        msgbox "Erro ao gerar certificado auto-assinado."
        return 1
    fi
    
    chmod 444 "$cert_file"
    
    msgbox "Certificado auto-assinado gerado com sucesso!\n\nArquivos:\n- Chave privada: $key_file\n- Certificado: $cert_file\n\nUse estes arquivos no Nginx!"
    return 0
}

# Assinar certificado com CA privada
sign_with_ca() {
    local ca_key="$CA_DIR/ca-key.pem"
    local ca_cert="$CA_DIR/ca-cert.pem"
    local csr_file="$CERT_DIR/${DOMAIN_NAME}.csr"
    local cert_file="$CERT_DIR/${DOMAIN_NAME}-cert.pem"
    
    if [ ! -f "$ca_key" ] || [ ! -f "$ca_cert" ]; then
        msgbox "Erro: CA não encontrada. Gere a CA primeiro (opção 1)."
        return 1
    fi
    
    if [ ! -f "$csr_file" ]; then
        msgbox "Erro: CSR não encontrado. Gere o CSR primeiro (opção 2)."
        return 1
    fi
    
    dialog --infobox "Assinando certificado com CA privada..." 0 0
    
    # Criar arquivo de extensões para SubjectAltName
    local ext_file="/tmp/${DOMAIN_NAME}.ext"
    cat > "$ext_file" <<EOF
subjectAltName = DNS:$DOMAIN_NAME,DNS:*.${DOMAIN_NAME#*.}
EOF
    
    # Assinar o certificado
    openssl x509 -req -in "$csr_file" \
        -CA "$ca_cert" \
        -CAkey "$ca_key" \
        -CAcreateserial \
        -out "$cert_file" \
        -days $DAYS_VALIDITY \
        -extensions v3_req -extfile "$ext_file" \
        2>/dev/null
    
    if [ $? -ne 0 ]; then
        msgbox "Erro ao assinar o certificado."
        rm -f "$ext_file"
        return 1
    fi
    
    chmod 444 "$cert_file"
    rm -f "$ext_file"
    
    msgbox "Certificado assinado com sucesso!\n\nArquivo:\n- Certificado: $cert_file"
    return 0
}

# Gerar arquivo completo (chave + certificado)
generate_combined() {
    dialog --infobox "Gerando arquivo combinado (chave + certificado)..." 0 0
    
    local key_file="$CERT_DIR/${DOMAIN_NAME}-key.pem"
    local cert_file="$CERT_DIR/${DOMAIN_NAME}-cert.pem"
    local combined_file="$CERT_DIR/${DOMAIN_NAME}-combined.pem"
    
    if [ ! -f "$key_file" ] || [ ! -f "$cert_file" ]; then
        msgbox "Erro: Chave ou certificado não encontrado."
        return 1
    fi
    
    cat "$key_file" "$cert_file" > "$combined_file"
    chmod 400 "$combined_file"
    
    msgbox "Arquivo combinado gerado!\n\nArquivo:\n- Combined: $combined_file"
    return 0
}

# Visualizar informações do certificado
view_cert_info() {
    local cert_file="$CERT_DIR/${DOMAIN_NAME}-cert.pem"
    
    if [ ! -f "$cert_file" ]; then
        msgbox "Certificado não encontrado: $cert_file"
        return 1
    fi
    
    dialog --title "Informações do Certificado" --textbox <(openssl x509 -in "$cert_file" -text -noout) 0 0
}

# Gerar relatório de certificados
generate_report() {
    local report_file="/tmp/certificates_report_$(date +%Y%m%d_%H%M%S).txt"
    
    {
        echo "================================================================"
        echo "         RELATÓRIO DE CERTIFICADOS SSL/TLS"
        echo "================================================================"
        echo "Data: $(date '+%d/%m/%Y %H:%M:%S')"
        echo "Host: $(hostname -f)"
        echo "IP: $(hostname -I | awk '{print $1}')"
        echo ""
        echo "DIRETÓRIOS:"
        echo "  CA: $CA_DIR"
        echo "  Certificados: $CERT_DIR"
        echo ""
        echo "ARQUIVO DE CERTIFICADOS:"
        echo ""
        
        if [ -d "$CA_DIR" ]; then
            echo "Certificados da CA ($CA_DIR):"
            ls -lh "$CA_DIR" 2>/dev/null | tail -n +2 | awk '{print "  " $9 " (" $5 ")"}'
            echo ""
        fi
        
        if [ -d "$CERT_DIR" ]; then
            echo "Certificados do Servidor ($CERT_DIR):"
            ls -lh "$CERT_DIR" 2>/dev/null | tail -n +2 | awk '{print "  " $9 " (" $5 ")"}'
            echo ""
        fi
        
        echo "CERTIFICADOS GERADOS:"
        echo ""
        
        for cert in "$CERT_DIR"/*-cert.pem; do
            if [ -f "$cert" ]; then
                echo "Certificado: $(basename $cert)"
                openssl x509 -in "$cert" -noout -subject -dates | sed 's/^/  /'
                echo ""
            fi
        done
        
        echo "================================================================"
    } > "$report_file"
    
    dialog --title "Relatório de Certificados" --textbox "$report_file" 0 0
    msgbox "Relatório salvo em: $report_file"
}

# Menu principal
main_menu() {
    show_banner
    
    while true; do
        choice=$(dialog --clear --stdout \
            --title "Geração de Certificados SSL/TLS - Pedro Nelson" \
            --menu "Escolha uma opção:" 20 70 11 \
            1 "Coletar dados (Domain, País, etc)" \
            2 "Gerar CA privada (auto-assinada)" \
            3 "Gerar chave privada + CSR" \
            4 "Gerar certificado auto-assinado" \
            5 "Assinar CSR com CA privada" \
            6 "Gerar arquivo combinado (chave+cert)" \
            7 "Visualizar informações do certificado" \
            8 "Gerar relatório de certificados" \
            9 "Executar completo (1 a 6 com CA)" \
            10 "Executar completo (1 a 4 sem CA)" \
            0 "Sair")

        case $choice in
            1) collect_data && msgbox "Dados coletados com sucesso!" ;;
            2) 
                if [ -z "$DOMAIN_NAME" ]; then
                    msgbox "Primeiro colete os dados (opção 1)."
                else
                    create_dirs && generate_ca
                fi
                ;;
            3)
                if [ -z "$DOMAIN_NAME" ]; then
                    msgbox "Primeiro colete os dados (opção 1)."
                else
                    create_dirs && generate_csr
                fi
                ;;
            4)
                if [ -z "$DOMAIN_NAME" ]; then
                    msgbox "Primeiro colete os dados (opção 1)."
                else
                    create_dirs && generate_self_signed
                fi
                ;;
            5)
                if [ -z "$DOMAIN_NAME" ]; then
                    msgbox "Primeiro colete os dados (opção 1)."
                else
                    sign_with_ca
                fi
                ;;
            6)
                if [ -z "$DOMAIN_NAME" ]; then
                    msgbox "Primeiro colete os dados (opção 1)."
                else
                    generate_combined
                fi
                ;;
            7)
                if [ -z "$DOMAIN_NAME" ]; then
                    msgbox "Primeiro colete os dados (opção 1)."
                else
                    view_cert_info
                fi
                ;;
            8) generate_report ;;
            9)
                if collect_data; then
                    clear
                    echo -e "${BLUE}Executando geração completa com CA privada...${NC}"
                    create_dirs
                    generate_ca && generate_csr && sign_with_ca && generate_combined
                    msgbox "Geração completa finalizada!"
                fi
                ;;
            10)
                if collect_data; then
                    clear
                    echo -e "${BLUE}Executando geração completa (auto-assinado)...${NC}"
                    create_dirs
                    generate_self_signed && generate_combined
                    msgbox "Geração completa finalizada!"
                fi
                ;;
            0) break ;;
            *) msgbox "Opção inválida!" ;;
        esac
    done
}

# Inicia o programa
main_menu
clear
echo -e "${GREEN}Script de certificados finalizado. Pedro Nelson agradece!${NC}"
echo "Certificados disponíveis em: $CERT_DIR"
echo "CA disponível em: $CA_DIR"
