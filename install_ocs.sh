#!/bin/bash
# Script interativo de instalação do OCS Inventory Server - Debian 13
# Usando dialog para interface mais amigável
# Autor: Pedro Nelson

# Função para exibir banner
show_banner() {
    clear
    echo "================================================================"
    echo "        OCS INVENTORY SERVER INSTALLATION CONSOLE              "
    echo "================================================================"
    echo "  Autor: Pedro Nelson"
    echo "  Host:  $(hostname -f)"
    echo "  Data:  $(date '+%d/%m/%Y %H:%M:%S')"
    echo "================================================================"
    echo
}

# Verificar se está como root
if [[ $EUID -ne 0 ]]; then
    echo "Este script deve ser executado como root."
    exit 1
fi

# Verificar se dialog está instalado
if ! command -v dialog &> /dev/null; then
    apt update && apt install -y dialog
fi

# Variáveis globais
OCS_DB_PASSWORD=""
MYSQL_ROOT_PASSWORD=""  # Deixe vazio se root do mysql não tiver senha
OCS_SERVER_CONF="/etc/apache2/conf-available/z-ocsinventory-server.conf"
OCS_REST_CONF="/etc/apache2/conf-available/zz-ocsinventory-restapi.conf"
OCS_WEB_CONF="/etc/ocsinventory-reports/dbconfig.inc.php"
OCS_INSTALL_PHP="/usr/share/ocsinventory-reports/ocsreports/install.php"

# Função para exibir mensagem de informação
msgbox() {
    dialog --title "Informação" --msgbox "$1" 10 60
}

# Função para perguntar sim/não
yesno() {
    dialog --title "Confirmação" --yesno "$1" 10 60
    return $?
}

# Função para entrada de senha (com confirmação)
ask_password() {
    local password password2
    while true; do
        password=$(dialog --stdout --title "Senha do Banco" --passwordbox "Digite a senha para o usuário 'ocs' do MySQL:" 10 60)
        [ $? -ne 0 ] && return 1
        password2=$(dialog --stdout --title "Confirme a senha" --passwordbox "Confirme a senha:" 10 60)
        [ $? -ne 0 ] && return 1
        if [ "$password" == "$password2" ] && [ -n "$password" ]; then
            echo "$password"
            return 0
        else
            dialog --title "Erro" --msgbox "As senhas não coincidem ou estão vazias. Tente novamente." 10 60
        fi
    done
}

# Etapa 1: Instalar dependências e repositório
etapa1() {
    dialog --title "Etapa 1" --infobox "Instalando dependências e configurando repositório OCS..." 10 60
    sleep 2
    apt update
    apt install -y wget perl curl gpg sudo perl apache2 cpanminus make gcc \
        libapache2-mod-perl2 apache2-dev libsoap-lite-perl libapache2-mod-perl2-dev \
        libdb-dev lsb-release
    echo "deb http://deb.ocsinventory-ng.org/debian/ $(lsb_release -cs) main" > /etc/apt/sources.list.d/ocsinventory.list
    curl -fsSL https://deb.ocsinventory-ng.org/pubkey.gpg | gpg --dearmor -o /etc/apt/trusted.gpg.d/ocs-archive-keyring.gpg
    apt update
    msgbox "Dependências e repositório configurados com sucesso."
}

# Etapa 2: Instalar módulos Perl
etapa2() {
    dialog --title "Etapa 2" --infobox "Instalando módulos Perl via CPAN (pode demorar)..." 10 60
    cpanm -n XML::Entities SOAP::Transport::HTTP Net::IP Apache::DBI Apache::DB
    # Validação
    if perl -e '
        use XML::Entities;         print "XML::Entities        => $INC{\"XML/Entities.pm\"}\n";
        use SOAP::Transport::HTTP; print "SOAP::Transport::HTTP=> $INC{\"SOAP/Transport/HTTP.pm\"}\n";
        use Net::IP;               print "Net::IP              => $INC{\"Net/IP.pm\"}\n";
        use Apache::DBI;           print "Apache::DBI          => $INC{\"Apache/DBI.pm\"}\n";
    ' 2>/dev/null; then
        msgbox "Módulos Perl instalados e validados com sucesso."
    else
        msgbox "Falha na validação dos módulos Perl. Verifique manualmente."
    fi
}

# Etapa 3: Instalar pacotes OCS Inventory
etapa3() {
    dialog --title "Etapa 3" --infobox "Instalando pacotes OCS Inventory..." 10 60
    export DEBIAN_FRONTEND=noninteractive
    apt install -y ocsinventory-agent ocsinventory-server ocsinventory
    unset DEBIAN_FRONTEND
    msgbox "Pacotes OCS instalados. Agora você precisa executar o wizard web (próxima etapa)."
}

# Etapa 4: Instrução para o wizard web (manual)
etapa4() {
    IP=$(hostname -I | awk '{print $1}')
    msgbox "Acesse o wizard web para criar o banco de dados:\n\nhttp://$IP/ocsreports/install.php\n\nSiga as instruções na tela (use as configurações padrão).\n\nApós concluir, pressione OK para continuar."
}

# Etapa 5: Alterar senha do banco de dados
etapa5() {
    local senha
    senha=$(ask_password)
    [ $? -ne 0 ] && return 1
    OCS_DB_PASSWORD="$senha"
    # Executa comando mysql
    if [ -z "$MYSQL_ROOT_PASSWORD" ]; then
        mysql -u root <<EOF
ALTER USER 'ocs'@'localhost' IDENTIFIED BY '${OCS_DB_PASSWORD}';
FLUSH PRIVILEGES;
EOF
    else
        mysql -u root -p"${MYSQL_ROOT_PASSWORD}" <<EOF
ALTER USER 'ocs'@'localhost' IDENTIFIED BY '${OCS_DB_PASSWORD}';
FLUSH PRIVILEGES;
EOF
    fi
    msgbox "Senha do usuário 'ocs' alterada com sucesso para: $OCS_DB_PASSWORD"
}

# Etapa 6: Ajustes no PHP
etapa6() {
    dialog --title "Etapa 6" --infobox "Ajustando configurações do PHP..." 10 60
    PHPVER=$(php -r 'echo PHP_MAJOR_VERSION.".".PHP_MINOR_VERSION;')
    INI="/etc/php/${PHPVER}/apache2/php.ini"
    sed -i -E \
        -e 's|^[;[:space:]]*memory_limit[[:space:]]*=.*|memory_limit = 256M|' \
        -e 's|^[;[:space:]]*post_max_size[[:space:]]*=.*|post_max_size = 100M|' \
        -e 's|^[;[:space:]]*upload_max_filesize[[:space:]]*=.*|upload_max_filesize = 100M|' \
        -e 's|^[;[:space:]]*max_execution_time[[:space:]]*=.*|max_execution_time = 360|' \
        -e 's|^[;[:space:]]*date\.timezone[[:space:]]*=.*|date.timezone = America/Sao_Paulo|' \
        "$INI"
    msgbox "Configurações do PHP ajustadas (memory_limit, post_max_size, upload_max_filesize, timezone)."
}

# Etapa 7: Atualizar credenciais nos arquivos de configuração
etapa7() {
    if [ -z "$OCS_DB_PASSWORD" ]; then
        dialog --title "Aviso" --msgbox "A senha do banco ainda não foi definida. Por favor, execute a etapa 5 primeiro." 10 60
        return 1
    fi
    dialog --title "Etapa 7" --infobox "Atualizando credenciais nos arquivos de configuração..." 10 60
    sleep 2

    # REST API
    if [ -f "$OCS_REST_CONF" ]; then
        sed -i "s/^$ENV{OCS_DB_PWD}.*/$ENV{OCS_DB_PWD} = '${OCS_DB_PASSWORD}';/" "$OCS_REST_CONF"
    else
        cat > "$OCS_REST_CONF" <<EOF
# Configuração da REST API do OCS Inventory
PerlSetEnv OCS_DB_HOST localhost
PerlSetEnv OCS_DB_PORT 3306
PerlSetEnv OCS_DB_NAME ocsweb
PerlSetEnv OCS_DB_USER ocs
PerlSetEnv OCS_DB_PWD ${OCS_DB_PASSWORD}
EOF
    fi

    # Servidor OCS
    if [ -f "$OCS_SERVER_CONF" ]; then
        sed -i "s/PerlSetVar OCS_DB_PWD .*/PerlSetVar OCS_DB_PWD ${OCS_DB_PASSWORD}/" "$OCS_SERVER_CONF"
        # Habilita aceitação de TAG update
        if ! grep -q "OCS_OPT_ACCEPT_TAG_UPDATE_FROM_CLIENT" "$OCS_SERVER_CONF"; then
            echo "PerlSetEnv OCS_OPT_ACCEPT_TAG_UPDATE_FROM_CLIENT 1" >> "$OCS_SERVER_CONF"
        else
            sed -i "s/.*OCS_OPT_ACCEPT_TAG_UPDATE_FROM_CLIENT.*/PerlSetEnv OCS_OPT_ACCEPT_TAG_UPDATE_FROM_CLIENT 1/" "$OCS_SERVER_CONF"
        fi
    else
        msgbox "Arquivo $OCS_SERVER_CONF não encontrado. Verifique a instalação."
    fi

    # Interface Web
    if [ -f "$OCS_WEB_CONF" ]; then
        sed -i "s/define('PSWD_BASE'.*/define('PSWD_BASE', '${OCS_DB_PASSWORD}');/" "$OCS_WEB_CONF"
    else
        cat > "$OCS_WEB_CONF" <<EOF
<?php
define('DB_NAME', 'ocsweb');
define('DB_USER', 'ocs');
define('DB_PASSWORD', '${OCS_DB_PASSWORD}');
define('DB_HOST', 'localhost');
define('DB_PORT', '3306');
define('PSWD_BASE', '${OCS_DB_PASSWORD}');
?>
EOF
    fi

    msgbox "Credenciais atualizadas nos arquivos de configuração."
}

# Etapa 8: Remover install.php e reiniciar serviços
etapa8() {
    dialog --title "Etapa 8" --infobox "Removendo install.php e reiniciando serviços..." 10 60
    if [ -f "$OCS_INSTALL_PHP" ]; then
        rm -f "$OCS_INSTALL_PHP"
        msgbox "Arquivo install.php removido."
    else
        msgbox "Arquivo install.php já não existe."
    fi
    systemctl restart apache2 mariadb
    msgbox "Serviços Apache e MariaDB reiniciados."
}

# Etapa 9: Instalação completa (executa todas em ordem, com pausa para wizard)
etapa_completa() {
    etapa1
    etapa2
    etapa3
    etapa4  # wizard manual
    # Após wizard, pergunta a senha
    local senha
    senha=$(ask_password)
    [ $? -ne 0 ] && return 1
    OCS_DB_PASSWORD="$senha"
    etapa5  # na verdade a etapa5 já usa a senha, mas ela pergunta novamente; vou reutilizar a senha
    # Para evitar perguntar de novo, vou chamar diretamente a alteração da senha
    if [ -z "$MYSQL_ROOT_PASSWORD" ]; then
        mysql -u root <<EOF
ALTER USER 'ocs'@'localhost' IDENTIFIED BY '${OCS_DB_PASSWORD}';
FLUSH PRIVILEGES;
EOF
    else
        mysql -u root -p"${MYSQL_ROOT_PASSWORD}" <<EOF
ALTER USER 'ocs'@'localhost' IDENTIFIED BY '${OCS_DB_PASSWORD}';
FLUSH PRIVILEGES;
EOF
    fi
    etapa6
    etapa7
    etapa8
    IP=$(hostname -I | awk '{print $1}')
    msgbox "Instalação completa! Acesse a interface em http://$IP/ocsreports\nUsuário padrão: admin / admin"
}

# Menu principal usando dialog
show_banner
while true; do
    OPCAO=$(dialog --stdout --title "Instalador OCS Inventory - Pedro Nelson" \
        --menu "Escolha uma opção:" 20 70 10 \
        1 "Instalar dependências e repositório" \
        2 "Instalar módulos Perl" \
        3 "Instalar pacotes OCS Inventory" \
        4 "Wizard web (manual - instruções)" \
        5 "Alterar senha do banco de dados" \
        6 "Ajustar configurações do PHP" \
        7 "Atualizar credenciais nos arquivos" \
        8 "Remover install.php e reiniciar serviços" \
        9 "Executar instalação completa (1 a 8)" \
        0 "Sair")
    case $OPCAO in
        1) etapa1 ;;
        2) etapa2 ;;
        3) etapa3 ;;
        4) etapa4 ;;
        5) etapa5 ;;
        6) etapa6 ;;
        7) etapa7 ;;
        8) etapa8 ;;
        9) etapa_completa ;;
        0) break ;;
        *) dialog --title "Erro" --msgbox "Opção inválida!" 10 30 ;;
    esac
done

clear
echo "Instalação encerrada."
