#!/bin/bash
# Von labwc nach dem Anmelden gestartet: Hilfsdienst und Chromium im Vollbild, beide mit Neustart.
( while true; do python3 /opt/familyhub/familyhub-geraet.py 2>&1 | logger -t familyhub; sleep 5; done ) &

# Mauszeiger ausblenden (Tastenkürzel aus rc.xml)
( sleep 15; wtype -M logo -k F12 -m logo ) &

until curl -fsS -o /dev/null http://127.0.0.1:8090/; do sleep 1; done

BROWSER=$(command -v chromium || command -v chromium-browser)
while true; do
  "$BROWSER" --kiosk --ozone-platform=wayland --noerrdialogs --disable-infobars --no-first-run \
    --password-store=basic --disable-session-crashed-bubble --disable-component-update \
    --lang=de --disable-features=Translate,TranslateUI \
    --disable-extensions --disable-background-networking --renderer-process-limit=1 \
    --disk-cache-size=20000000 --user-data-dir="$HOME/.config/familyhub-chromium" \
    http://127.0.0.1:8090/ >/dev/null 2>&1
  sleep 3
done
