#!/usr/bin/env bash
set -euo pipefail

if [ "$(id -u)" -ne 0 ]; then
  echo "Bitte als root ausführen (sudo)." >&2
  exit 1
fi

ADMIN_USER="${ADMIN_USER:-admin}"
if ! [[ "$ADMIN_USER" =~ ^[A-Za-z0-9_]+$ ]]; then
  echo "Ungültiger ADMIN_USER: nur Buchstaben, Zahlen und _ erlaubt." >&2
  exit 1
fi

gen_password() {
  local pw=""
  while [ "${#pw}" -lt 28 ]; do
    if command -v openssl >/dev/null 2>&1; then
      pw="$pw$(openssl rand -base64 64 | tr -dc 'A-Za-z0-9')"
    else
      pw="$pw$(LC_ALL=C tr -dc 'A-Za-z0-9' < /dev/urandom | head -c 64)"
    fi
  done
  printf '%s' "${pw:0:28}"
}
ADMIN_PASS="$(gen_password)"

EXPOSE="${EXPOSE:-}"
if [ -z "$EXPOSE" ]; then
  read -r -p "Soll der Admin-User von außen erreichbar sein? [j/N] " answer || answer=""
  case "${answer,,}" in
    j|ja|y|yes) EXPOSE="yes" ;;
    *)          EXPOSE="no"  ;;
  esac
fi

if [ "$EXPOSE" = "yes" ]; then
  ADMIN_HOST='%'
  BIND_ADDR='0.0.0.0'
else
  ADMIN_HOST='localhost'
  BIND_ADDR='127.0.0.1'
fi

export DEBIAN_FRONTEND=noninteractive
echo "Installiere MariaDB..."
apt-get update -qq
apt-get install -y -qq mariadb-server mariadb-client >/dev/null

systemctl enable --now mariadb >/dev/null 2>&1 || service mariadb start

for _ in $(seq 1 30); do
  mariadb -u root -e "SELECT 1;" >/dev/null 2>&1 && break
  sleep 1
done
if ! mariadb -u root -e "SELECT 1;" >/dev/null 2>&1; then
  echo "MariaDB ist nicht erreichbar." >&2
  exit 1
fi

echo "Richte Datenbank ein..."
mariadb -u root <<SQL
DELETE FROM mysql.user WHERE User='';
DROP DATABASE IF EXISTS test;
DELETE FROM mysql.db WHERE Db='test' OR Db='test\\_%';
CREATE USER IF NOT EXISTS '${ADMIN_USER}'@'${ADMIN_HOST}' IDENTIFIED BY '${ADMIN_PASS}';
ALTER USER '${ADMIN_USER}'@'${ADMIN_HOST}' IDENTIFIED BY '${ADMIN_PASS}';
GRANT ALL PRIVILEGES ON *.* TO '${ADMIN_USER}'@'${ADMIN_HOST}' WITH GRANT OPTION;
FLUSH PRIVILEGES;
SQL

mariadb -u root <<'SQL'
DELETE FROM mysql.user WHERE User='root' AND Host NOT IN ('localhost','127.0.0.1','::1');
FLUSH PRIVILEGES;
SQL

mkdir -p /etc/mysql/mariadb.conf.d
cat > /etc/mysql/mariadb.conf.d/99-bind-address.cnf <<EOF
[mysqld]
bind-address = ${BIND_ADDR}
EOF

systemctl restart mariadb >/dev/null 2>&1 || service mariadb restart

if [ "$EXPOSE" = "yes" ]; then
  if command -v ufw >/dev/null 2>&1 && ufw status 2>/dev/null | grep -q "Status: active"; then
    if ufw status 2>/dev/null | grep -qE '(^|[[:space:]])3306/tcp'; then
      echo "ufw-Regel für 3306/tcp existiert bereits."
    else
      ufw allow 3306/tcp >/dev/null 2>&1 || true
    fi
  else
    echo "Hinweis: Port 3306 ggf. noch in Firewall/Cloud-Provider freigeben sofern gesperrt."
  fi
fi

CRED_FILE="/root/mariadb-admin-credentials"
( umask 077; cat > "$CRED_FILE" <<EOF
MariaDB Admin-Zugangsdaten
Benutzer: $ADMIN_USER
Passwort: $ADMIN_PASS
Host:     $ADMIN_HOST
EOF
)
chmod 600 "$CRED_FILE"

echo
echo "MariaDB ist fertig eingerichtet."
echo "  Benutzer:  $ADMIN_USER"
echo "  Passwort:  $ADMIN_PASS"
echo "  Host:      $ADMIN_HOST"
if [ "$EXPOSE" = "yes" ]; then
  echo "  Zugriff:   öffentlich -> mariadb -u $ADMIN_USER -p -h <SERVER-IP>"
else
  echo "  Zugriff:   nur lokal -> mariadb -u $ADMIN_USER -p"
fi
echo
echo "Eine Kopie liegt unter $CRED_FILE (chmod 600, nur für root lesbar)."
echo "Speichere die Zugangsdaten zusätzlich sicher ab (z.B. Passwortmanager)."
