#!/bin/bash
# Script Principal de Configuração da Infraestrutura OCS Inventory com Nginx Proxy Reverso
# Orquestrador que gerencia todos os scripts de instalação e hardening
# Autor: Pedro Nelson
# Uso: executar como root

# Função para exibir banner
show_banner() {
    clear
    echo "================================================================"
    echo "    OCS INVENTORY INFRASTRUCTURE SETUP - ORCHESTRATOR            "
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

# Variáveis globais
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
INSTALL_OCS_SCRIPT="$SCRIPT_DIR/install_ocs.sh"
NGINX_PROXY_SCRIPT="$SCRIPT_DIR/nginx_ocs_proxy.sh"
HARDENING_SCRIPT="$SCRIPT_DIR/hardening_apache_firewall.sh"
CREATE_CA_SCRIPT="$SCRIPT_DIR/criar_ca.sh"
LOG_DIR="/var/log/ocs_setup"
LOG_FILE="$LOG_DIR/setup_$(date +%Y%m%d_%H%M%S).log"

# Verificar se é root
if [[ $EUID -ne 0 ]]; then
    echo -e "${RED}Este script deve ser executado como root.${NC}"
    exit 1
fi

# Verificar se dialog está instalado
if ! command -v dialog &> /dev/null; then
    apt update && apt install -y dialog
fi

# Criar diretório de logs
mkdir -p "$LOG_DIR"

# Função para registrar no log
log_message() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $1" | tee -a "$LOG_FILE"
}

# Função para exibir mensagem em dialog
msgbox() {
    dialog --msgbox "$1" 0 0
}

# Função para perguntar sim/não
yesno() {
    dialog --yesno "$1" 0 0
    return $?
}

# Função para mostrar status
show_status() {
    local status=$1
    local message=$2
    if [ $status -eq 0 ]; then
        echo -e "${GREEN}✓${NC} $message"
        log_message "✓ $message"
    else
        echo -e "${RED}✗${NC} $message"
        log_message "✗ $message"
    fi
}

# Função para validar scripts
validate_scripts() {
    dialog --title "Validação" --infobox "Validando scripts necessários..." 0 0
    sleep 1
    
    local missing_scripts=""
    
    [ ! -f "$INSTALL_OCS_SCRIPT" ] && missing_scripts="${missing_scripts}\n  - install_ocs.sh"
    [ ! -f "$NGINX_PROXY_SCRIPT" ] && missing_scripts="${missing_scripts}\n  - nginx_ocs_proxy.sh"
    [ ! -f "$HARDENING_SCRIPT" ] && missing_scripts="${missing_scripts}\n  - hardening_apache_firewall.sh"
    [ ! -f "$CREATE_CA_SCRIPT" ] && missing_scripts="${missing_scripts}\n  - criar_ca.sh"
    
    if [ -n "$missing_scripts" ]; then
        msgbox "ERRO: Scripts não encontrados no diretório:\n$SCRIPT_DIR\n\nScripts faltando:$missing_scripts"
        return 1
    fi
    
    # Verificar permissão de execução
    chmod +x "$INSTALL_OCS_SCRIPT"
    chmod +x "$NGINX_PROXY_SCRIPT"
    chmod +x "$HARDENING_SCRIPT"
    chmod +x "$CREATE_CA_SCRIPT"
    
    log_message "Todos os scripts validados com sucesso"
    return 0
}

# Função para criar certificados
run_create_ca() {
    log_message "Iniciando criação de certificados..."
    bash "$CREATE_CA_SCRIPT"
    if [ $? -eq 0 ]; then
        show_status 0 "Certificados criados com sucesso"
        return 0
    else
        show_status 1 "Erro ao criar certificados"
        return 1
    fi
}

# Função para instalar OCS Inventory
run_install_ocs() {
    log_message "Iniciando instalação do OCS Inventory..."
    bash "$INSTALL_OCS_SCRIPT" 2>&1 | tee -a "$LOG_FILE"
    if [ ${PIPESTATUS[0]} -eq 0 ]; then
        show_status 0 "OCS Inventory instalado com sucesso"
        return 0
    else
        show_status 1 "Erro ao instalar OCS Inventory"
        return 1
    fi
}

# Função para configurar Nginx Proxy
run_nginx_proxy() {
    log_message "Iniciando configuração do Nginx Proxy Reverso..."
    bash "$NGINX_PROXY_SCRIPT" 2>&1 | tee -a "$LOG_FILE"
    if [ ${PIPESTATUS[0]} -eq 0 ]; then
        show_status 0 "Nginx Proxy configurado com sucesso"
        return 0
    else
        show_status 1 "Erro ao configurar Nginx Proxy"
        return 1
    fi
}

# Função para aplicar hardening
run_hardening() {
    log_message "Iniciando hardening do Apache e Firewall..."
    bash "$HARDENING_SCRIPT" 2>&1 | tee -a "$LOG_FILE"
    if [ ${PIPESTATUS[0]} -eq 0 ]; then
        show_status 0 "Hardening aplicado com sucesso"
        return 0
    else
        show_status 1 "Erro ao aplicar hardening"
        return 1
    fi
}

# Função para verificar status do sistema
check_system_status() {
    dialog --title "Status do Sistema" --infobox "Verificando status dos serviços..." 0 0
    sleep 1
    
    local status_msg="Status dos Serviços:\n\n"
    
    # Verificar Apache
    if systemctl is-active --quiet apache2; then
        status_msg="${status_msg}Apache2: ${GREEN}✓ Ativo${NC}\n"
    else
        status_msg="${status_msg}Apache2: ${RED}✗ Inativo${NC}\n"
    fi
    
    # Verificar Nginx
    if systemctl is-active --quiet nginx; then
        status_msg="${status_msg}Nginx: ${GREEN}✓ Ativo${NC}\n"
    else
        status_msg="${status_msg}Nginx: ${RED}✗ Inativo${NC}\n"
    fi
    
    # Verificar MySQL/MariaDB
    if systemctl is-active --quiet mariadb 2>/dev/null || systemctl is-active --quiet mysql 2>/dev/null; then
        status_msg="${status_msg}MariaDB/MySQL: ${GREEN}✓ Ativo${NC}\n"
    else
        status_msg="${status_msg}MariaDB/MySQL: ${RED}✗ Inativo${NC}\n"
    fi
    
    # Verificar firewall
    if systemctl is-active --quiet ufw 2>/dev/null; then
        status_msg="${status_msg}UFW: ${GREEN}✓ Ativo${NC}\n"
    else
        status_msg="${status_msg}UFW: ${RED}✗ Inativo${NC}\n"
    fi
    
    local ip=$(hostname -I | awk '{print $1}')
    status_msg="${status_msg}\nIP do servidor: $ip\n"
    status_msg="${status_msg}URL esperada: https://$(hostname -f)\n"
    
    msgbox "$status_msg"
    log_message "Verificação de status realizada"
}

# Função para visualizar logs
view_logs() {
    if [ -f "$LOG_FILE" ]; then
        dialog --title "Logs da Instalação" --textbox "$LOG_FILE" 0 0
    else
        msgbox "Nenhum arquivo de log encontrado ainda."
    fi
}

# Função para instalação completa guiada
complete_installation() {
    dialog --title "Instalação Completa" --yesno "Executar instalação completa?\n\nSerão executadas as seguintes etapas:\n1. Criar Certificados SSL\n2. Instalar OCS Inventory\n3. Configurar Nginx Proxy Reverso\n4. Aplicar Hardening\n\nIsso pode levar bastante tempo. Continuar?" 0 0
    if [ $? -ne 0 ]; then
        return 1
    fi
    
    clear
    log_message "=== INICIANDO INSTALAÇÃO COMPLETA ==="
    
    echo -e "${BLUE}Etapa 1/4: Criando Certificados SSL${NC}"
    run_create_ca
    [ $? -ne 0 ] && return 1
    
    echo ""
    echo -e "${BLUE}Etapa 2/4: Instalando OCS Inventory${NC}"
    run_install_ocs
    [ $? -ne 0 ] && return 1
    
    echo ""
    echo -e "${BLUE}Etapa 3/4: Configurando Nginx Proxy Reverso${NC}"
    run_nginx_proxy
    [ $? -ne 0 ] && return 1
    
    echo ""
    echo -e "${BLUE}Etapa 4/4: Aplicando Hardening${NC}"
    run_hardening
    [ $? -ne 0 ] && return 1
    
    echo ""
    log_message "=== INSTALAÇÃO COMPLETA CONCLUÍDA COM SUCESSO ==="
    msgbox "Instalação completa finalizada com sucesso!\n\nVerifique os logs em:\n$LOG_FILE"
    return 0
}

# Menu principal
main_menu() {
    show_banner
    log_message "=== INICIANDO SETUP PRINCIPAL ==="
    
    # Validar scripts na primeiro uso
    if ! validate_scripts; then
        msgbox "Falha na validação dos scripts. Abortando."
        exit 1
    fi
    
    while true; do
        choice=$(dialog --clear --stdout \
            --title "Setup OCS Inventory - Pedro Nelson" \
            --menu "Escolha uma opção:" 20 70 12 \
            1 "Criar Certificados SSL (criar_ca.sh)" \
            2 "Instalar OCS Inventory (install_ocs.sh)" \
            3 "Configurar Nginx Proxy (nginx_ocs_proxy.sh)" \
            4 "Aplicar Hardening (hardening_apache_firewall.sh)" \
            5 "Executar Instalação Completa (1 a 4)" \
            6 "Verificar Status do Sistema" \
            7 "Visualizar Logs" \
            8 "Abrir diretório de scripts em terminal" \
            0 "Sair")

        case $choice in
            1) run_create_ca ;;
            2) run_install_ocs ;;
            3) run_nginx_proxy ;;
            4) run_hardening ;;
            5) complete_installation ;;
            6) check_system_status ;;
            7) view_logs ;;
            8) 
                clear
                echo "Diretório de scripts: $SCRIPT_DIR"
                echo "Digite 'exit' para voltar ao menu"
                bash -i
                ;;
            0) break ;;
            *) msgbox "Opção inválida!" ;;
        esac
    done
    
    log_message "=== SETUP ENCERRADO ==="
}

# Inicia o programa
main_menu
clear
echo -e "${GREEN}Setup finalizado. Pedro Nelson agradece!${NC}"
echo "Logs disponíveis em: $LOG_DIR"
