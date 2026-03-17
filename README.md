# 📋 OCS Inventory Infrastructure Setup - Documentação

## Autor
**Pedro Nelson** - Infraestrutura e Segurança

## Visão Geral

Conjunto de scripts bash para automatizar a instalação e hardening completo de uma infraestrutura OCS Inventory com Nginx como proxy reverso SSL/TLS.

---

## 📁 Estrutura de Scripts

### 1. **setup.sh** (Principal - Orquestrador)
Script principal que gerencia todos os outros modules.

**Funcionalidades:**
- Menu centralizado para todos os processos
- Validação automática de scripts dependentes
- Sistema de logging detalhado
- Verificação de status do sistema
- Execução sequencial ou individual de etapas

**Uso:**
```bash
sudo ./setup.sh
```

**Opções do Menu:**
1. Criar Certificados SSL (criar_ca.sh)
2. Instalar OCS Inventory (install_ocs.sh)
3. Configurar Nginx Proxy Reverso (nginx_ocs_proxy.sh)
4. Aplicar Hardening Apache/Firewall (hardening_apache_firewall.sh)
5. **Executar Instalação Completa** (todas as etapas 1-4)
6. Verificar Status do Sistema
7. Visualizar Logs
8. Abrir Terminal no Diretório de Scripts
9. Sair

---

### 2. **criar_ca.sh** (Certificados SSL/TLS)
Gera todos os certificados e chaves necessárias para hardening SSL/TLS.

**Funcionalidades:**
- Gerar CA privada (Certificate Authority)
- Gerar chaves privadas RSA-2048/4096
- Gerar CSR (Certificate Signing Request)
- Certificados auto-assinados
- Assinar CSR com CA privada
- Gerar arquivos combinados (chave+cert)
- Visualizar informações de certificados
- Gerar relatórios

**Diretórios Padrão:**
- CA: `/etc/ssl/ca/`
- Certificados: `/etc/ssl/private/`

**Opções do Menu:**
1. Coletar dados (Domain, País, Organização, etc)
2. Gerar CA privada (auto-assinada)
3. Gerar chave privada + CSR
4. Gerar certificado auto-assinado
5. Assinar CSR com CA privada
6. Gerar arquivo combinado
7. Visualizar informações do certificado
8. Gerar relatório de certificados
9. **Executar Completo com CA** (opções 1-6)
10. **Executar Completo Auto-Assinado** (opções 1-4)

**Certificados Gerados:**
```
/etc/ssl/ca/
  ├── ca-key.pem           # Chave privada da CA
  └── ca-cert.pem          # Certificado da CA

/etc/ssl/private/
  ├── ocs.nelsonsecurity.net-key.pem          # Chave privada do servidor
  ├── ocs.nelsonsecurity.net-cert.pem         # Certificado do servidor
  └── ocs.nelsonsecurity.net-combined.pem     # Arquivo combinado
```

---

### 3. **install_ocs.sh** (Instalação OCS Inventory)
Instalação completa do OCS Inventory Server em Debian 13.

**Funcionalidades:**
- Instalação de dependências e repositórios
- Instalação de módulos Perl (CPAN)
- Instalação de pacotes OCS Inventory
- Configuração do banco de dados
- Ajustes de PHP (memory_limit, upload_max_filesize, timezone)
- Atualização de credenciais
- Limpeza de install.php

**Etapas:**
1. Instalar dependências e repositório
2. Instalar módulos Perl
3. Instalar pacotes OCS
4. Wizard web (manual)
5. Alterar senha do banco de dados
6. Ajustar configurações PHP
7. Atualizar credenciais nos arquivos
8. Remover install.php e reiniciar serviços
9. **Executar instalação completa**

**Acesso Pós-Instalação:**
```
URL: http://<IP>/ocsreports/install.php (primeiro acesso)
Usuário padrão: admin
Senha padrão: admin
```

---

### 4. **nginx_ocs_proxy.sh** (Proxy Reverso SSL/TLS)
Configura Nginx como proxy reverso com SSL/TLS hardening.

**Funcionalidades:**
- Instalação do Nginx
- Configuração de proxy reverso
- SSL/TLS com TLS 1.2 e 1.3
- HSTS (HTTP Strict-Transport-Security)
- CSP (Content-Security-Policy)
- OCSP Stapling
- Geração de dhparam (Diffie-Hellman)
- Autenticação básica para API
- Suporte a WebSocket

**Locais Proxiados:**
- `/ocsreports/` - Interface web
- `/ocsinventory/` - API do agente
- `/ocsapi/` - API REST
- `/download/` - Download de arquivos

**Cabeçalhos de Segurança Configurados:**
- Strict-Transport-Security (HSTS)
- X-Frame-Options (DENY)
- X-Content-Type-Options (nosniff)
- X-XSS-Protection
- Referrer-Policy
- Permissions-Policy (Geolocation, Microphone, Camera desabilitados)
- Content-Security-Policy

**Etapas:**
1. Instalar Nginx
2. Limpar sites-enabled
3. Coletar dados de configuração
4. Gerar configuração do proxy
5. Gerar dhparam (2048 ou 3072 bits)
6. Desabilitar server_tokens
7. Validar e reiniciar Nginx
8. Testar SSL com testssl.sh
9. Corrigir alertas do OCS (SOAP/SNMP)
10. Alterar idioma para pt-BR
11. **Executar configuração completa**

---

### 5. **hardening_apache_firewall.sh** (Hardening Apache)
Aplicanda hardening de segurança no Apache e firewall.

**Funcionalidades:**
- Configurar Apache para ouvir apenas em localhost
- Mod_remoteip (confiar no Nginx proxy)
- Desabilitar módulos desnecessários
- Ocultar versão do Apache (ServerTokens)
- Configurar firewall UFW
- Reiniciar serviços

**Etapas:**
1. Definir porta do Apache (back-end)
2. Configurar Apache para localhost
3. Configurar mod_remoteip
4. Desabilitar módulos desnecessários
5. Ocultar versão Apache
6. Configurar firewall (UFW)
7. Reiniciar Apache
8. Verificar status Nginx
9. **Executar todas as etapas**

**Resultado Final:**
- Apache escuta apenas em `127.0.0.1:8080`
- Nginx aceita conexões em portas 80/443
- Porta 8080 bloqueada para acesso externo
- Headers de versão ocultados

---

## 🚀 Como Usar

### Instalação Rápida (Recomendado)

```bash
# 1. Navegar até o diretório
cd /home/nelson/ocs

# 2. Executar como root
sudo ./setup.sh

# 3. Escolher opção 5: Executar Instalação Completa
# Será executado:
#   - Criar Certificados SSL
#   - Instalar OCS Inventory
#   - Configurar Nginx Proxy
#   - Aplicar Hardening
```

### Instalação Manual (Por Etapas)

```bash
# Executar cada script individualmente
sudo ./criar_ca.sh
sudo ./install_ocs.sh
sudo ./nginx_ocs_proxy.sh
sudo ./hardening_apache_firewall.sh
```

---

## 📊 Variáveis de Configuração

### criar_ca.sh
```bash
CERT_DIR="/etc/ssl/private"
CA_DIR="/etc/ssl/ca"
DAYS_VALIDITY="365"          # Dias até expiração
KEY_SIZE="2048"              # Tamanho da chave RSA
COUNTRY="BR"                 # País
STATE="MINAS_GERAIS"         # Estado
CITY="Belo Horizonte"        # Cidade
ORGANIZATION="Pedro Nelson"  # Organização
OU="IT Security"             # Unidade Organizacional
EMAIL="admin@nelsonsecurity.net"
```

### hardening_apache_firewall.sh
```bash
BACKEND_PORT="8080"          # Porta do Apache (back-end)
```

### nginx_ocs_proxy.sh
```bash
BACKEND_URL="http://127.0.0.1:8080"  # URL do backend Apache
DH_PARAM="/etc/nginx/dhparam.pem"    # Arquivo Diffie-Hellman
```

---

## 📝 Logs

Todos os logs são salvos em:
```
/var/log/ocs_setup/setup_YYYYMMDD_HHMMSS.log
```

Para visualizar logs pelo menu principal do setup.sh, escolha opção 7.

---

## 🔐 Arquitetura de Segurança Final

```
┌─────────────────────────────────────────────────────────┐
│                   Internet (HTTPS)                       │
│                   Porta 443, 80                          │
└────────────────────────┬────────────────────────────────┘
                         │
            ┌────────────▼────────────┐
            │   Nginx (Proxy Reverso) │
            │  - SSL/TLS Hardening    │
            │  - Firewall (UFW)       │
            │  - HSTS, CSP, etc       │
            │  - Remove headers       │
            └────────────┬────────────┘
                         │ X-Forwarded-For
                         │ X-Real-IP
                         │ Porta 8080
            ┌────────────▼────────────┐
            │   Apache (Back-end)     │
            │  - localhost:8080       │
            │  - mod_remoteip         │
            │  - Módulos reduzidos    │
            │  - Headers ocultos      │
            └────────────┬────────────┘
                         │
            ┌────────────▼────────────┐
            │  OCS Inventory + DB     │
            │  MySQL/MariaDB          │
            └─────────────────────────┘
```

---

## ✅ Checklist Pós-Instalação

- [ ] Script setup.sh executado sem erros
- [ ] Certificados SSL gerados em `/etc/ssl/private/`
- [ ] Nginx ativo e escutando em 0.0.0.0:80 e 0.0.0.0:443
- [ ] Apache ativo e escutando em 127.0.0.1:8080
- [ ] Firewall UFW habilitado
- [ ] Banco de dados OCS criado e acessível
- [ ] Interface web acessível em https://seu-dominio/ocsreports
- [ ] Certificado SSL válido (sem avisos no navegador)

---

## 🐛 Troubleshooting

### Nginx não inicia
```bash
# Validar configuração
sudo nginx -t

# Ver logs
sudo tail -f /var/log/nginx/error.log
```

### Apache não responde
```bash
# Verificar status
sudo systemctl status apache2

# Ver logs
sudo tail -f /var/log/apache2/error.log
```

### Certificado com erro
```bash
# Verificar validade
openssl x509 -in /etc/ssl/private/seu-dominio-cert.pem -noout -dates

# Gerar novo certificado via criar_ca.sh
sudo ./criar_ca.sh
```

### Firewall bloqueando acesso
```bash
# Ver regras UFW
sudo ufw status verbose

# Permitir porta específica
sudo ufw allow 80/tcp
sudo ufw allow 443/tcp
```

---

## 📞 Suporte

Para problemas ou perguntas, verificar logs em:
- `/var/log/ocs_setup/`
- `/var/log/nginx/`
- `/var/log/apache2/`

---

**Última atualização:** Março 2026
**Autor:** Pedro Nelson
**Versão:** 1.0
