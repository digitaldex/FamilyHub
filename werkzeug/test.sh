#!/usr/bin/env bash
# Testet den Arbeitsstand in einem Wegwerf-Container. Gebraucht wird nur Docker, kein Elixir.
# Läuft Docker auf einem anderen Rechner: FAMILYHUB_DOCKER_SSH=<ssh-ziel> setzen, dauerhaft in werkzeug/lokal.env.
# Der Container hat keinen Port und keinen Datenordner und beendet sich nach 8 Stunden selbst.
#
#   test.sh                       alle Tests
#   test.sh browser editor        werkzeug/browser/editor.py mit Server und Chromium ausführen;
#                                 Bilder landen in /tmp/familyhub/bild (oder FAMILYHUB_BILDER)
#   test.sh sperrdatei            mix.lock nach neuen Paketen aktualisieren
#   test.sh logo                  logo.png aus logo.svg erzeugen
#   test.sh motive                berechnete Hintergründe neu erzeugen
#   test.sh ende                 Container beenden
set -euo pipefail
cd "$(dirname "$0")/.."
C=familyhub-bau
BILD=hexpm/elixir:1.20.5-erlang-28.5.0.11-debian-trixie-20261218-slim
[ ! -f werkzeug/lokal.env ] || . werkzeug/lokal.env
aussen() { if [ -n "${FAMILYHUB_DOCKER_SSH:-}" ]; then ssh "$FAMILYHUB_DOCKER_SSH" "$1"; else bash -c "$1"; fi; }
drin() { aussen "docker exec -i -w /app $C bash -c '$1'"; }

if [ "${1:-}" = ende ]; then aussen "docker stop -t 2 $C"; exit; fi

aussen "docker ps -q --filter name=$C | grep -q . || {
  docker run -d --rm --name $C --memory 3g --cpus 4 $BILD sleep 28800 >/dev/null
  docker exec $C sh -c 'apt-get update -qq; apt-get install -y -qq build-essential git ca-certificates curl procps chromium python3-pip >/dev/null 2>&1
    pip install -q --break-system-packages playwright 2>/dev/null; mix local.hex --force; mix local.rebar --force; mkdir -p /app' >/dev/null; }" 2>/dev/null
tar -cf - --exclude=.git . | drin 'rm -rf lib module test config priv; tar -xf -'

case "${1:-tests}" in
  tests)
    drin 'export MIX_ENV=test; mix deps.get >/dev/null; mix test --warnings-as-errors 2>&1' | tail -80 ;;
  sperrdatei)
    drin 'mix deps.get >&2; cat mix.lock' > mix.lock.neu && mv mix.lock.neu mix.lock ;;
  logo)
    drin 'printf "<style>*{margin:0}</style>" > /tmp/l.html; cat priv/static/logo.svg >> /tmp/l.html
      chromium --headless --no-sandbox --window-size=512,512 --default-background-color=00000000 --screenshot=/tmp/logo.png /tmp/l.html >/dev/null 2>&1; cat /tmp/logo.png' > priv/static/logo.png ;;
  motive)
    # die sechs berechneten Landschaften in 1080 x 1920 erzeugen
    drin 'cat > /tmp/hg.py' < werkzeug/hintergruende.py
    drin 'apt-get install -y -qq python3-opencv python3-numpy >/dev/null 2>&1; rm -rf /tmp/hg; mkdir /tmp/hg; cd /tmp/hg; python3 /tmp/hg.py >&2; cd bilder; for f in *.jpg; do mv $f m-$f; done; tar -cf - *.jpg' | tar -xf - -C priv/bilder ;;
  browser)
    cat werkzeug/browser/gemeinsam.py "werkzeug/browser/$2.py" | drin 'cat > /tmp/browser.py; echo "srv.terminate()" >> /tmp/browser.py'
    drin 'export MIX_ENV=prod; mix deps.get >/dev/null 2>&1; mix compile 2>&1 | grep -iE "error|warning"
      rm -rf /tmp/bild /tmp/daten; mkdir -p /tmp/bild; timeout 240 python3 /tmp/browser.py 2>&1' | tail -60 || true
    mkdir -p ${FAMILYHUB_BILDER:-/tmp/familyhub}
    drin 'tar -cf - -C /tmp bild' | tar -xf - -C ${FAMILYHUB_BILDER:-/tmp/familyhub} ;;
  *) sed -n '2,15p' "$0"; exit 1 ;;
esac
