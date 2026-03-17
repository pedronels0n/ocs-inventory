#!/bin/bash
# Script de configuração do Nginx como proxy reverso para OCS Inventory (backend Apache)
# Autor: Pedro Nelson
# Uso: executar como root

# Função para exibir banner
show_banner() {
    clear
    echo "================================================================"
    echo "      NGINX PROXY REVERSE CONFIGURATION CONSOLE                "
    echo "================================================================"
    echo "  Autor: Pedro Nelson"
    echo "  Host:  $(hostname -f)"
    echo "  Data:  $(date '+%d/%m/%Y %H:%M:%S')"
    echo "================================================================"
    echo
}

# Verifica se é root
if [[ $EUID -ne 0 ]]; then
    echo "Este script deve ser executado como root."
    exit 1
fi

# Verifica se dialog está instalado
if ! command -v dialog &> /dev/null; then
    apt update && apt install -y dialog
fi

# Variáveis globais
NGINX_CONF_DIR="/etc/nginx/sites-available"
NGINX_ENABLED_DIR="/etc/nginx/sites-enabled"
NGINX_CONF_FILE="$NGINX_CONF_DIR/ocs_proxy.conf"
NGINX_MAIN_CONF="/etc/nginx/nginx.conf"
DH_PARAM="/etc/nginx/dhparam.pem"
SSL_CERT=""
SSL_KEY=""
SSL_CA=""
SERVER_NAME=""
SERVER_IP=""
BACKEND_URL=""               # URL do backend Apache (ex: http://127.0.0.1:8080)
USE_AUTH="no"
AUTH_USER=""
AUTH_PASS=""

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

# Função para criar usuário htpasswd (para proteger a API)
create_htpasswd() {
    local auth_dir="/etc/nginx/auth"
    local htpasswd_file="$auth_dir/ocsapi.htpasswd"
    mkdir -p "$auth_dir"
    if [ -n "$AUTH_USER" ] && [ -n "$AUTH_PASS" ]; then
        echo "$AUTH_PASS" | htpasswd -ci "$htpasswd_file" "$AUTH_USER"
        msgbox "Usuário $AUTH_USER criado em $htpasswd_file"
    else
        msgbox "Usuário ou senha vazios. Não foi possível criar."
    fi
}

# Passo 1: Instalar nginx e dependências
install_nginx() {
    dialog --infobox "Instalando nginx e utilitários..." 0 0
    apt update && apt install -y nginx apache2-utils openssl
    msgbox "Nginx instalado com sucesso."
}

# Passo 2: Limpar sites-enabled (opcional)
clean_sites() {
    rm -f "$NGINX_ENABLED_DIR"/*
    msgbox "Arquivos de sites-enabled removidos."
}

# Passo 3: Coletar dados de configuração
collect_data() {
    inputbox "Configuração do Nginx" "Digite o FQDN do servidor (ex: ocs.nelsonsecurity.net):" "ocs.nelsonsecurity.net" SERVER_NAME || return 1
    inputbox "Configuração do Nginx" "Digite o IP do servidor (ex: 10.0.0.207):" "10.0.0.207" SERVER_IP || return 1
    inputbox "Backend OCS" "URL do backend Apache (ex: http://127.0.0.1:8080):" "http://127.0.0.1:8080" BACKEND_URL || return 1
    inputbox "Certificado SSL" "Caminho completo do certificado (.crt):" "/etc/ssl/mycert.crt" SSL_CERT || return 1
    inputbox "Certificado SSL" "Caminho completo da chave privada (.key):" "/etc/ssl/mykey.key" SSL_KEY || return 1

    if [ ! -f "$SSL_CERT" ] || [ ! -f "$SSL_KEY" ]; then
        msgbox "Atenção: Um ou ambos os arquivos de certificado não existem. A configuração pode falhar."
    fi

    if yesno "Deseja usar um certificado de CA intermediária (ssl_trusted_certificate)?"; then
        inputbox "CA intermediária" "Caminho do arquivo CA (ex: /etc/ssl/NELSONSECURITY-CA.crt):" "" SSL_CA
        if [ ! -f "$SSL_CA" ]; then
            msgbox "Arquivo CA não encontrado. Prosseguindo sem ele."
            SSL_CA=""
        fi
    else
        SSL_CA=""
    fi

    if yesno "Deseja proteger a API (/ocsapi) com autenticação básica?"; then
        USE_AUTH="yes"
        inputbox "Autenticação API" "Nome de usuário para a API:" "admin" AUTH_USER || return 1
        inputbox "Autenticação API" "Senha para a API:" "" AUTH_PASS || return 1
    else
        USE_AUTH="no"
    fi
}

# Passo 4: Gerar arquivo de configuração do Nginx
generate_config() {
    local auth_block=""
    if [ "$USE_AUTH" = "yes" ]; then
        auth_block="
        auth_basic \"OCS Api area\";
        auth_basic_user_file /etc/nginx/auth/ocsapi.htpasswd;"
    fi

    # Cria diretório para logs se não existir
    mkdir -p /var/log/nginx

    cat > "$NGINX_CONF_FILE" <<EOF
# Configuração do proxy reverso Nginx para OCS Inventory
# Adaptado para NelsonSecurity

# Redirecionamento HTTP -> HTTPS
server {
    listen 80;
    listen [::]:80;
    server_name $SERVER_NAME $SERVER_IP;
    return 301 https://$SERVER_NAME\$request_uri;
}

# Servidor HTTPS
server {
    listen 443 ssl;
    listen [::]:443 ssl;
    http2 on;

    server_name $SERVER_NAME $SERVER_IP;

    # Certificados SSL
    ssl_certificate $SSL_CERT;
    ssl_certificate_key $SSL_KEY;

    # Protocolos e cifras
    ssl_protocols TLSv1.2 TLSv1.3;
    ssl_prefer_server_ciphers on;
    ssl_dhparam $DH_PARAM;
    ssl_ciphers 'ECDHE-ECDSA-AES256-GCM-SHA384:ECDHE-RSA-AES256-GCM-SHA384:ECDHE-ECDSA-CHACHA20-POLY1305:ECDHE-RSA-CHACHA20-POLY1305:ECDHE-ECDSA-AES128-GCM-SHA256:ECDHE-RSA-AES128-GCM-SHA256';
    ssl_session_timeout 1d;
    ssl_session_cache shared:SSL:50m;
    ssl_session_tickets off;  # Garante Perfect Forward Secrecy
EOF

    if [ -n "$SSL_CA" ]; then
        cat >> "$NGINX_CONF_FILE" <<EOF
    # OCSP Stapling
    ssl_stapling on;
    ssl_stapling_verify on;
    ssl_trusted_certificate $SSL_CA;
EOF
    else
        cat >> "$NGINX_CONF_FILE" <<EOF
    # OCSP Stapling desabilitado (sem CA)
    # ssl_stapling on;
EOF
    fi

    cat >> "$NGINX_CONF_FILE" <<EOF

    # Cabeçalhos de segurança
    add_header Strict-Transport-Security "max-age=63072000; includeSubDomains; preload" always;
    add_header X-Frame-Options "DENY" always;
    add_header X-Content-Type-Options "nosniff" always;
    add_header X-XSS-Protection "1; mode=block" always;
    add_header Referrer-Policy "no-referrer-when-downgrade" always;
    add_header Permissions-Policy "geolocation=(), microphone=(), camera=()" always;
    add_header Content-Security-Policy "default-src 'self'; script-src 'self' 'unsafe-inline' 'unsafe-eval'; style-src 'self' 'unsafe-inline'; img-src 'self' data:; font-src 'self'; connect-src 'self'; frame-ancestors 'none';" always;

    # Remover cabeçalhos que possam expor tecnologia
    proxy_hide_header X-Powered-By;

    # Logs
    access_log /var/log/nginx/ocs_access.log;
    error_log /var/log/nginx/ocs_error.log warn;

    # Locais de proxy para o OCS (backend Apache)
    location /ocsreports/ {
        proxy_pass ${BACKEND_URL}/ocsreports/;
        proxy_buffering off;
        proxy_http_version 1.1;
        proxy_set_header Host \$host;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$scheme;
        proxy_set_header Upgrade \$http_upgrade;
        proxy_set_header Connection "upgrade";
    }

    location /ocsinventory/ {
        proxy_pass ${BACKEND_URL}/ocsinventory/;
        proxy_buffering off;
        proxy_http_version 1.1;
        proxy_set_header Host \$host;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$scheme;
        proxy_set_header Upgrade \$http_upgrade;
        proxy_set_header Connection "upgrade";
    }

    location /ocsapi {
        $auth_block
        proxy_pass ${BACKEND_URL}/ocsapi;
        proxy_buffering off;
        proxy_http_version 1.1;
        proxy_set_header Host \$host;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$scheme;
        proxy_set_header Upgrade \$http_upgrade;
        proxy_set_header Connection "upgrade";
    }

    location /download {
        proxy_read_timeout      300;
        proxy_connect_timeout   300;
        proxy_send_timeout      300;
        client_max_body_size    1G;
        proxy_pass ${BACKEND_URL}/download;
        proxy_buffering off;
        proxy_http_version 1.1;
        proxy_set_header Host \$host;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$scheme;
        proxy_set_header Upgrade \$http_upgrade;
        proxy_set_header Connection "upgrade";
    }
}
EOF

    # Cria link simbólico
    ln -sf "$NGINX_CONF_FILE" "$NGINX_ENABLED_DIR/"

    msgbox "Arquivo de configuração gerado em $NGINX_CONF_FILE"
}

# Passo 5: Gerar dhparam (opcional)
generate_dhparam() {
    if yesno "Deseja gerar o parâmetro Diffie-Hellman (dhparam) com 3072 bits?\nIsso pode levar alguns minutos."; then
        dialog --infobox "Gerando dhparam (3072 bits). Aguarde..." 0 0
        openssl dhparam -out "$DH_PARAM" 3072
        msgbox "dhparam gerado em $DH_PARAM"
    else
        # Gera um de 2048 bits mais rápido (menos seguro, mas funcional)
        dialog --infobox "Gerando dhparam (2048 bits)..." 0 0
        openssl dhparam -out "$DH_PARAM" 2048
        msgbox "dhparam de 2048 bits gerado. Para produção, prefira 3072 bits."
    fi
}

# Passo 6: Desabilitar server_tokens no nginx.conf
disable_server_tokens() {
    if grep -q "^[[:space:]]*server_tokens[[:space:]]*off" "$NGINX_MAIN_CONF"; then
        msgbox "server_tokens já está desabilitado."
    else
        sed -i '/^http {/a \    server_tokens off;' "$NGINX_MAIN_CONF"
        msgbox "server_tokens desabilitado no nginx.conf"
    fi
}

# Passo 7: Validar e reiniciar nginx
validate_restart() {
    dialog --infobox "Validando configuração do nginx..." 0 0
    nginx -t
    if [ $? -eq 0 ]; then
        systemctl restart nginx
        msgbox "Nginx reiniciado com sucesso."
    else
        msgbox "Erro na configuração do nginx. Verifique manualmente."
        return 1
    fi
}

# Passo 8: Testar SSL com testssl.sh (opcional)
test_ssl() {
    if yesno "Deseja testar a segurança SSL com testssl.sh?"; then
        if ! command -v git &> /dev/null; then
            apt install -y git
        fi
        cd /tmp
        if [ ! -d "testssl.sh" ]; then
            git clone https://github.com/drwetter/testssl.sh.git
        fi
        cd testssl.sh
        local cmd="./testssl.sh https://$SERVER_NAME"
        if [ -n "$SSL_CA" ]; then
            cmd="$cmd --add-ca=$SSL_CA"
        fi
        dialog --infobox "Executando testssl.sh. Aguarde..." 0 0
        $cmd > /tmp/testssl_result.txt 2>&1
        dialog --textbox /tmp/testssl_result.txt 0 0
        rm -f /tmp/testssl_result.txt
    fi
}

# Passo 9: Correção de alertas do OCS (SOAP e SNMP) - opcional
fix_ocs_alerts() {
    if yesno "Deseja corrigir alertas comuns do OCS (SOAP, SNMP)?"; then
        dialog --infobox "Instalando módulo Apache2::SOAP via CPAN..." 0 0
        cpanm -n Apache2::SOAP
        msgbox "Módulo Apache2::SOAP instalado."

        # Adiciona variável SNMP no z-ocsinventory-server.conf
        local snmp_conf="/etc/apache2/conf-available/z-ocsinventory-server.conf"
        if [ -f "$snmp_conf" ]; then
            if ! grep -q "OCS_OPT_SNMP_LINK_TAG" "$snmp_conf"; then
                echo "PerlSetEnv OCS_OPT_SNMP_LINK_TAG 0" >> "$snmp_conf"
                msgbox "Variável SNMP adicionada em $snmp_conf"
            else
                msgbox "Variável SNMP já existe."
            fi
        else
            msgbox "Arquivo $snmp_conf não encontrado. Verifique a instalação do OCS."
        fi
    fi
}

# Passo 10: Alterar idioma do OCS para pt-BR
set_language_ptbr() {
    if yesno "Deseja alterar o idioma padrão do OCS Reports para português do Brasil?"; then
        local var_php="/usr/share/ocsinventory-reports/ocsreports/var.php"
        if [ -f "$var_php" ]; then
            sed -i "s/define('DEFAULT_LANGUAGE', 'en_GB');/define('DEFAULT_LANGUAGE', 'br_BR');/" "$var_php"
            msgbox "Idioma alterado para br_BR em $var_php"
        else
            msgbox "Arquivo $var_php não encontrado."
        fi
    fi
}

# Passo 11: Configuração completa (executa etapas principais)
complete_setup() {
    install_nginx
    clean_sites
    collect_data
    generate_config
    if [ "$USE_AUTH" = "yes" ]; then
        create_htpasswd
    fi
    generate_dhparam
    disable_server_tokens
    validate_restart
    msgbox "Configuração completa executada. Verifique se o backend Apache está rodando."
}

# Menu principal
main_menu() {
    show_banner
    while true; do
        choice=$(dialog --clear --stdout \
            --title "Configuração do Nginx Proxy Reverso com SSL Hardening - Pedro Nelson" \
            --menu "Escolha uma opção (NelsonSecurity):" 22 75 12 \
            1 "Instalar Nginx e dependências" \
            2 "Limpar sites-enabled" \
            3 "Coletar dados de configuração" \
            4 "Gerar configuração do proxy" \
            5 "Gerar dhparam" \
            6 "Desabilitar server_tokens" \
            7 "Validar e reiniciar Nginx" \
            8 "Testar SSL com testssl.sh" \
            9 "Corrigir alertas do OCS (SOAP/SNMP)" \
            10 "Alterar idioma do OCS para pt-BR" \
            11 "Executar configuração completa (1 a 7)" \
            0 "Sair")

        case $choice in
            1) install_nginx ;;
            2) clean_sites ;;
            3) collect_data ;;
            4) 
                if [ -z "$SERVER_NAME" ]; then
                    msgbox "Primeiro colete os dados (opção 3)."
                else
                    generate_config
                    if [ "$USE_AUTH" = "yes" ]; then
                        create_htpasswd
                    fi
                fi
                ;;
            5) generate_dhparam ;;
            6) disable_server_tokens ;;
            7) validate_restart ;;
            8) test_ssl ;;
            9) fix_ocs_alerts ;;
            10) set_language_ptbr ;;
            11) complete_setup ;;
            0) break ;;
            *) msgbox "Opção inválida!" ;;
        esac
    done
}

# Inicia o menu
main_menu
clear
echo "Script finalizado. Pedro Nelson agradece!"
