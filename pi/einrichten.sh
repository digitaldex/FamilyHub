#!/bin/bash
# Richtet einen frisch installierten Pi mit Raspberry Pi OS Lite als FamilyHub-Display ein.
# Aufruf auf dem Pi:  sudo bash einrichten.sh 192.168.1.20:8090
set -euo pipefail
SERVER="${1:?Bitte die Serveradresse angeben, z. B. sudo bash einrichten.sh 192.168.1.20:8090}"
[ "$(id -u)" = 0 ] || { echo "Bitte mit sudo starten."; exit 1; }
WER="${SUDO_USER:?Bitte als normaler Benutzer mit sudo starten}"
HEIM="$(getent passwd "$WER" | cut -d: -f6)"
HIER="$(cd "$(dirname "$0")" && pwd)"

echo "→ Pakete"
apt-get update -q
apt-get install -y --no-install-recommends labwc chromium python3 python3-websockets wlr-randr wlopm wtype curl cec-utils fonts-noto-color-emoji

# Zugriff auf den HDMI-Anschluss für CEC (Fernseher schalten)
usermod -aG video,render "$WER"

echo "→ Programm und Serveradresse"
install -d /opt/familyhub /etc/familyhub
install -m 755 "$HIER/familyhub-geraet.py" "$HIER/kiosk.sh" /opt/familyhub/
echo "$SERVER" > /etc/familyhub/server
# Das Programm läuft unter diesem Benutzer und lässt sich so auch aus der Ferne ohne root aktualisieren
chown -R "$WER:$WER" /opt/familyhub /etc/familyhub
# Einzige Ausnahme von der Passwortabfrage bei sudo: neu starten
echo "$WER ALL=(root) NOPASSWD: /usr/bin/systemctl reboot" > /etc/sudoers.d/familyhub
chmod 440 /etc/sudoers.d/familyhub
visudo -cq || { rm /etc/sudoers.d/familyhub; echo "✗ sudo-Regel fehlerhaft, entfernt"; }

echo "→ Grafische Sitzung"
install -d -o "$WER" -g "$WER" "$HEIM/.config" "$HEIM/.config/labwc"
echo '/opt/familyhub/kiosk.sh &' > "$HEIM/.config/labwc/autostart"
cat > "$HEIM/.config/labwc/rc.xml" <<'EOF'
<?xml version="1.0"?>
<labwc_config>
  <keyboard><keybind key="W-F12"><action name="HideCursor"/></keybind></keyboard>
</labwc_config>
EOF
chown "$WER:$WER" "$HEIM/.config/labwc/autostart" "$HEIM/.config/labwc/rc.xml"

echo "→ Automatisch anmelden und starten"
install -d /etc/systemd/system/getty@tty1.service.d
cat > /etc/systemd/system/getty@tty1.service.d/familyhub.conf <<EOF
[Service]
ExecStart=
ExecStart=-/sbin/agetty --autologin $WER --noclear %I \$TERM
EOF
if ! grep -q familyhub "$HEIM/.bash_profile" 2>/dev/null; then
  cat >> "$HEIM/.bash_profile" <<'EOF'
[ -f ~/.profile ] && . ~/.profile
# familyhub: auf dem Bildschirm direkt die Anzeige starten, per SSH eine normale Konsole
if [ "$(tty)" = /dev/tty1 ]; then exec labwc; fi
EOF
  chown "$WER:$WER" "$HEIM/.bash_profile"
fi

echo "→ Robust für den Betrieb an schwer erreichbarer Stelle"
# Hängt sich das System auf, startet die Hardware den Pi nach 15 Sekunden neu
install -d /etc/systemd/system.conf.d
printf '[Manager]\nRuntimeWatchdogSec=15\nRebootWatchdogSec=2min\n' > /etc/systemd/system.conf.d/familyhub.conf
# WLAN-Stromsparen macht den Pi zeitweise unerreichbar
if [ -d /etc/NetworkManager/conf.d ]; then
  printf '[connection]\nwifi.powersave=2\n' > /etc/NetworkManager/conf.d/familyhub.conf
fi
# Protokoll auch nach einem Neustart lesbar, aber klein, um die SD-Karte zu schonen
install -d /etc/systemd/journald.conf.d /var/log/journal
printf '[Journal]\nStorage=persistent\nSystemMaxUse=50M\nSyncIntervalSec=15min\n' > /etc/systemd/journald.conf.d/familyhub.conf

systemctl daemon-reload
echo "✓ Fertig. Jetzt neu starten: sudo reboot"
echo "  Danach zeigt der Bildschirm einen Code, der im Backend unter „Displays“ eingegeben wird."
