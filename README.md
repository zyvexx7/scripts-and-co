# scripts and co

Sammlung nützlicher Setup- und Automatisierungs-Scripts.

## Inhalt

| Script | Beschreibung |
| --- | --- |
| [`setup-mariadb.sh`](setup-mariadb.sh) | Installiert MariaDB, härtet die Installation ab, legt einen Admin-User mit zufälligem Passwort an und konfiguriert optional externen Zugriff. |

## setup-mariadb.sh

Installiert und konfiguriert MariaDB auf Debian/Ubuntu vollautomatisch:

- installiert `mariadb-server` / `mariadb-client`
- entfernt anonyme User und die `test`-Datenbank (Härtung)
- legt einen Admin-User mit starkem Zufallspasswort an (`ALL PRIVILEGES`)
- entfernt jeglichen Remote-`root` (root bleibt lokal nutzbar, ist aber nie von außen erreichbar)
- fragt, ob der Admin-User von außen erreichbar sein soll, und setzt `bind-address` entsprechend
- öffnet bei öffentlichem Zugriff Port 3306 in `ufw` (falls aktiv, idempotent)
- speichert die Zugangsdaten unter `/root/mariadb-admin-credentials` (`chmod 600`)

### Verwendung

```bash
sudo ./setup-mariadb.sh
```

Nicht-interaktiv steuerbar per Umgebungsvariablen:

```bash
sudo EXPOSE=yes ADMIN_USER=dbadmin ./setup-mariadb.sh
```

| Variable | Standard | Bedeutung |
| --- | --- | --- |
| `ADMIN_USER` | `admin` | Name des Admin-Users (nur `[A-Za-z0-9_]`) |
| `EXPOSE` | *(interaktiv)* | `yes` = öffentlich erreichbar, sonst nur lokal |
