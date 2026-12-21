#!/bin/sh
# Installs (or with --uninstall removes) the Dira inventory report on this Linux client.
# Run from a checkout of the release repo (client-update-scripts):
#   export SMTP2GO_ADMIN_KEY='<from the password manager>'
#   sudo -E sh ./linux/install-linux.sh    (sh: the release repo does not keep the executable bit)
# The admin key only creates this machine's own key (inv-<hostname>, /email/send only) and is never stored.
set -eu
cd "$(dirname "$0")"
ETC=/etc/dira-inventory
LIB=/usr/local/lib/dira-inventory
API=https://api.smtp2go.com/v3

smtp2go() {  # path json
    [ -n "${SMTP2GO_ADMIN_KEY:-}" ] || { echo 'Set SMTP2GO_ADMIN_KEY (password manager) and run with sudo -E.' >&2; exit 1; }
    curl -fsS "$API/$1" -H 'Content-Type: application/json' -H "X-Smtp2go-Api-Key: $SMTP2GO_ADMIN_KEY" -d "$2"
}

if [ "${1:-}" = --uninstall ]; then
    if [ -f "$ETC/smtp2go.key" ]; then
        smtp2go api_keys/remove "{\"id\": \"$(cat "$ETC/smtp2go.key")\"}" >/dev/null
        echo "revoked SMTP2GO key inv-$(hostname)"
    fi
    systemctl disable --now dira-inventory.timer 2>/dev/null || true
    rm -f /etc/systemd/system/dira-inventory.service /etc/systemd/system/dira-inventory.timer
    systemctl daemon-reload
    rm -rf "$ETC" "$LIB"
    echo uninstalled
    exit 0
fi

install -d -m 700 "$ETC"
install -d -m 755 "$LIB"
install -m 755 inventory.py "$LIB/inventory.py"
openssl x509 -inform DER -in ../certs/inventory.cer -out "$ETC/inventory.pem"

if [ ! -f "$ETC/smtp2go.key" ]; then
    key=$(smtp2go api_keys/add "{\"description\": \"inv-$(hostname)\", \"endpoints\": [\"/email/send\"]}" |
          python3 -c 'import json,sys; d=json.load(sys.stdin)["data"]; print((d[0] if isinstance(d, list) else d)["api_key"])')
    (umask 077; printf %s "$key" > "$ETC/smtp2go.key")
    echo "created SMTP2GO key inv-$(hostname)"
fi

install -m 644 dira-inventory.service dira-inventory.timer /etc/systemd/system/
systemctl daemon-reload
systemctl enable --now dira-inventory.timer
systemctl start dira-inventory.service
echo "installed, first report sent (journalctl -u dira-inventory)"
