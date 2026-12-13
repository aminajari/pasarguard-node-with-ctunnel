#!/usr/bin/env bash
# PasarGuard Node + C-Tunnel: one installer, built on each project's official installer.
#
#   sudo bash pg-ctunnel.sh                          # interactive menu
#   sudo bash pg-ctunnel.sh iran                     # C-Tunnel only, then open its menu
#   sudo bash pg-ctunnel.sh kharej ['ctunnel://...'] # C-Tunnel + PasarGuard node
#   sudo bash pg-ctunnel.sh cert example.com        # Let's Encrypt certificate (run on Kharej)
#
# Offline C-Tunnel install: put the extracted "ctunnel-offline" folder next to this script.
set -euo pipefail

PG_URL="https://github.com/PasarGuard/scripts/raw/main/pg-node.sh"
CT_URL="https://raw.githubusercontent.com/CIAUB/C-Tunnel/main/install.sh"
CTUNNEL=/usr/local/bin/ctunnel
SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

die()   { printf '\n\033[31mx %s\033[0m\n' "$*" >&2; exit 1; }
step()  { printf '\n\033[36m> %s\033[0m\n' "$*"; }
fetch() { curl -fsSL --retry 3 --connect-timeout 15 --max-time 120 "$1" -o "$2" || die "download failed: $1"; }

[[ $EUID -eq 0 ]] || die "run with sudo"
command -v systemctl >/dev/null || die "systemd is required"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

ensure_curl() {
    command -v curl >/dev/null && return
    apt-get update -qq && apt-get install -y -qq curl
}

install_ctunnel() {
    if [[ -x $CTUNNEL ]]; then
        step "C-Tunnel already installed, skipping"
        return
    fi
    step "Installing C-Tunnel"
    local installer="$SELF_DIR/ctunnel-offline/install.sh"
    if [[ ! -f $installer ]]; then
        ensure_curl
        installer="$TMP/ctunnel-install.sh"
        fetch "$CT_URL" "$installer"
    fi
    CTUNNEL_NO_MENU=1 bash "$installer"
}

install_node() {
    # Re-running the official installer with -y would replace the API key and certificate.
    if [[ -x /usr/local/bin/pg-node && -f /opt/pg-node/docker-compose.yml ]]; then
        step "PasarGuard node already installed, skipping (API key and certificate unchanged)"
        grep -E '^(SERVICE_PORT|API_KEY)' /opt/pg-node/.env || true
        cat /var/lib/pg-node/certs/ssl_cert.pem || true
        return
    fi
    step "Installing PasarGuard node"
    ensure_curl
    fetch "$PG_URL" "$TMP/pg-node.sh"
    bash -c "$(<"$TMP/pg-node.sh")" @ -y install --self-signed --use-grpc --install-service
}

get_cert() {
    local domain="$1" dest="/var/lib/pg-node/certs/$1"
    local hook=/etc/letsencrypt/renewal-hooks/deploy/pg-node.sh
    [[ $domain =~ ^([A-Za-z0-9-]+\.)+[A-Za-z]{2,}$ ]] || die "invalid domain: $domain"
    [[ -z $(ss -ltnH 'sport = :80') ]] || die "port 80 is busy; free it and run: sudo bash $0 cert $domain"
    if ! command -v certbot >/dev/null; then
        step "Installing certbot"
        apt-get update -qq && apt-get install -y -qq certbot || die "could not install certbot"
    fi
    if command -v ufw >/dev/null; then ufw allow 80/tcp >/dev/null || true; fi
    step "Requesting a Let's Encrypt certificate for $domain"
    certbot certonly --standalone --non-interactive --agree-tos --register-unsafely-without-email \
        --keep-until-expiring --cert-name "$domain" -d "$domain" \
        || die "certificate failed: check the DNS record and that port 80 reaches this server"

    # The node container only sees /var/lib/pg-node, so copy there now and after each renewal.
    mkdir -p "$dest" "$(dirname "$hook")"
    cat >"$hook" <<'HOOK'
#!/bin/sh
set -e
d="/var/lib/pg-node/certs/$(basename "$RENEWED_LINEAGE")"
[ -d "$d" ] || exit 0
install -m 644 "$RENEWED_LINEAGE/fullchain.pem" "$d/fullchain.pem"
install -m 600 "$RENEWED_LINEAGE/privkey.pem" "$d/privkey.pem"
HOOK
    chmod 755 "$hook"
    RENEWED_LINEAGE="/etc/letsencrypt/live/$domain" "$hook" || die "could not copy the certificate"
    step "Certificate ready. Use these paths in the panel inbound:"
    printf '  %s/fullchain.pem\n  %s/privkey.pem\n' "$dest" "$dest"
}

role="${1:-}"
link="${2:-}"
domain=""

if [[ -z $role ]]; then
    printf '1) Kharej (abroad): C-Tunnel + PasarGuard node\n2) Iran: C-Tunnel only\n'
    read -rp "Choose [1/2]: " choice
    case $choice in
        1) role=kharej
           read -erp "Setup link from the Iran server (Enter to skip): " link
           read -erp "Domain for a certificate (Enter to skip): " domain ;;
        2) role=iran ;;
    esac
fi

if [[ $role == cert ]]; then
    [[ -n $link ]] || die "usage: sudo bash $0 cert example.com"
    get_cert "$link"
    exit 0
fi

[[ -z $link || $link =~ ^ctunnel://[A-Za-z0-9_-]+$ ]] || die "invalid setup link"

case $role in
    iran)
        install_ctunnel
        step "In the menu choose 'Setup Iran', then copy the setup link for the Kharej server"
        "$CTUNNEL"
        ;;
    kharej)
        install_ctunnel
        if [[ -n $link ]]; then
            step "Applying tunnel setup link"
            "$CTUNNEL" apply-link "$link"
        fi
        install_node   # prints the panel certificate and API key
        if [[ -n $domain ]]; then get_cert "$domain"; fi
        ;;
    *)
        die "usage: sudo bash $0 [iran|kharej ['ctunnel://...']|cert DOMAIN]"
        ;;
esac
