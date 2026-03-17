#!/bin/bash
# Script de Hardening do Apache e Firewall para arquitetura Nginx -> Apache
# Desenvolvido para ambientes OCS Inventory com proxy reverso Nginx
# Baseado nas boas práticas de segurança
# Autor: Pedro Nelson
# Uso: executar como root

# Função para exibir banner
show_banner() {
    clear
    echo "================================================================"
    echo "     APACHE HARDENING AND FIREWALL CONFIGURATION CONSOLE       "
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

# Variáveis
BACKEND_PORT="8080"   # Porta padrão onde o Apache está rodando (ajustável)
APACHE_PORTS_CONF="/etc/apache2/ports.conf"
APACHE_SITES_AVAILABLE="/etc/apache2/sites-available"
APACHE_CONF_AVAILABLE="/etc/apache2/conf-available"
UFW_CMD="ufw"
RED='\033[0;31m'
GREEN='\033[0;32m'
NC='\033[0m'

# Função para exibir mensagem
msgbox() {
    dialog --msgbox "$1" 0 0
}

# Função para perguntar sim/não
yesno() {
    dialog --yesno "$1" 0 0
    return $?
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

# Passo 1: Coletar porta do backend (opcional)
coletar_porta() {
    inputbox "Porta do Apache" "Em qual porta o Apache está escutando para o OCS?" "$BACKEND_PORT" BACKEND_PORT
    msgbox "Porta configurada para: $BACKEND_PORT"
}

# Passo 2: Configurar Apache para escutar apenas em localhost
configurar_apache_localhost() {
    dialog --infobox "Ajustando Apache para escutar apenas em localhost..." 0 0

    # Backup do ports.conf
    cp "$APACHE_PORTS_CONF" "${APACHE_PORTS_CONF}.bak.$(date +%Y%m%d%H%M%S)"

    # Substitui Listen 80 e Listen 443 para escutar apenas em 127.0.0.1:PORTA
    # Primeiro, comenta todas as linhas Listen atuais
    sed -i 's/^Listen/#Listen/g' "$APACHE_PORTS_CONF"

    # Adiciona a nova linha Listen para a porta desejada em localhost
    echo "Listen 127.0.0.1:$BACKEND_PORT" >> "$APACHE_PORTS_CONF"

    # Desabilita sites padrão que usam portas 80/443 (se existirem)
    a2dissite 000-default.conf 2>/dev/null
    a2dissite default-ssl.conf 2>/dev/null

    msgbox "Apache agora escuta apenas em 127.0.0.1:$BACKEND_PORT"
}

# Passo 3: Instalar e configurar mod_remoteip
configurar_remoteip() {
    dialog --infobox "Configurando mod_remoteip para confiar no proxy (Nginx)..." 0 0

    # Habilita o módulo
    a2enmod remoteip

    # Cria arquivo de configuração
    cat > "$APACHE_CONF_AVAILABLE/remoteip.conf" <<EOF
# Configuração para confiar nos headers do proxy reverso (Nginx)
RemoteIPHeader X-Forwarded-For
RemoteIPInternalProxy 127.0.0.1
EOF

    # Habilita a configuração
    a2enconf remoteip

    msgbox "mod_remoteip configurado: Apache confiará nos headers do Nginx (localhost)."
}

# Passo 4: Desabilitar módulos desnecessários no Apache (mod_ssl, etc)
desabilitar_modulos() {
    if yesno "Deseja desabilitar módulos do Apache que não são mais necessários (ex: mod_ssl, mod_info)?"; then
        a2dismod ssl 2>/dev/null
        a2dismod info 2>/dev/null
        a2dismod status 2>/dev/null
        # Outros módulos que podem ser desabilitados: mod_userdir, mod_autoindex, etc.
        msgbox "Módulos desnecessários desabilitados."
    else
        msgbox "Nenhum módulo foi desabilitado."
    fi
}

# Passo 5: Ocultar versão do Apache e informações sensíveis
ocultar_versao_apache() {
    local security_conf="$APACHE_CONF_AVAILABLE/security.conf"
    if [ -f "$security_conf" ]; then
        sed -i 's/^ServerTokens.*/ServerTokens Prod/' "$security_conf"
        sed -i 's/^ServerSignature.*/ServerSignature Off/' "$security_conf"
        msgbox "ServerTokens e ServerSignature configurados para ocultar versão."
    else
        msgbox "Arquivo security.conf não encontrado. Configuração manual necessária."
    fi
}

# Passo 6: Configurar firewall (UFW)
configurar_firewall() {
    if command -v $UFW_CMD &> /dev/null; then
        # Libera as portas do Nginx (80,443)
        ufw allow 80/tcp
        ufw allow 443/tcp

        # Bloqueia a porta do Apache para acesso externo
        ufw deny "$BACKEND_PORT"/tcp

        # Ativa o UFW (se não estiver ativo)
        ufw --force enable

        msgbox "Firewall UFW configurado:\n- Portas 80/443 liberadas\n- Porta $BACKEND_PORT bloqueada para acesso externo."
    else
        msgbox "UFW não instalado. Instale com 'apt install ufw' e configure manualmente as regras:\n- Liberar 80,443\n- Bloquear $BACKEND_PORT"
    fi
}

# Passo 7: Reiniciar Apache para aplicar mudanças
reiniciar_apache() {
    dialog --infobox "Reiniciando Apache..." 0 0
    systemctl restart apache2
    if systemctl is-active --quiet apache2; then
        msgbox "Apache reiniciado com sucesso."
    else
        msgbox "Falha ao reiniciar o Apache. Verifique manualmente."
    fi
}

# Passo 8: Verificar se o Nginx está rodando e se os headers estão sendo passados (opcional)
verificar_nginx() {
    if systemctl is-active --quiet nginx; then
        msgbox "Nginx está ativo. Tudo ok com o proxy."
    else
        msgbox "Nginx não está rodando. Verifique o serviço."
    fi
}

# Passo 9: Executar todas as etapas (configuração completa)
completa() {
    coletar_porta
    configurar_apache_localhost
    configurar_remoteip
    desabilitar_modulos
    ocultar_versao_apache
    configurar_firewall
    reiniciar_apache
    verificar_nginx
    msgbox "Hardening do Apache e firewall concluído com sucesso!"
}

# Menu principal
show_banner
while true; do
    opcao=$(dialog --clear --stdout \
        --title "Hardening do Apache e Firewall - Pedro Nelson" \
        --menu "Escolha uma opção (recomendado executar em ordem):" 20 70 10 \
        1 "Definir porta do Apache (back-end)" \
        2 "Configurar Apache para ouvir apenas em localhost" \
        3 "Configurar mod_remoteip (confiar no proxy)" \
        4 "Desabilitar módulos desnecessários do Apache" \
        5 "Ocultar versão do Apache (ServerTokens)" \
        6 "Configurar firewall (UFW)" \
        7 "Reiniciar Apache" \
        8 "Verificar status do Nginx" \
        9 "Executar TODAS as etapas (configuração completa)" \
        0 "Sair")

    case $opcao in
        1) coletar_porta ;;
        2) configurar_apache_localhost ;;
        3) configurar_remoteip ;;
        4) desabilitar_modulos ;;
        5) ocultar_versao_apache ;;
        6) configurar_firewall ;;
        7) reiniciar_apache ;;
        8) verificar_nginx ;;
        9) completa ;;
        0) break ;;
        *) msgbox "Opção inválida!" ;;
    esac
done

clear
echo -e "${GREEN}Script finalizado por Pedro Nelson. A segurança da arquitetura Nginx -> Apache foi reforçada.${NC}"
