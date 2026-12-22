#!/usr/bin/env python3
"""FamilyHub-Hilfsdienst auf dem Raspberry Pi.

Hält die eine Verbindung zum Server, bewahrt den letzten Stand auf und gibt ihn an den Browser auf
demselben Gerät weiter (nur lokal erreichbar). Läuft innerhalb der grafischen Sitzung.

Braucht nur python3 und python3-websockets.
"""
import hashlib
import json
import os
import random
import re
import shutil
import subprocess
import threading
import time
import urllib.error
import urllib.request
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

from websockets.exceptions import ConnectionClosed, InvalidStatus
from websockets.sync.client import connect

ORDNER = Path(os.environ.get("FAMILYHUB_ORDNER", Path.home() / ".local/share/familyhub"))
DATEIEN = ORDNER / "dateien"
PORT = int(os.environ.get("FAMILYHUB_PORT", "8090"))
TAKT = float(os.environ.get("FAMILYHUB_TAKT", "30"))
OHNE_SERVER_AN = 300
HINWEIS_NACH =float(os.environ.get("FAMILYHUB_HINWEIS_NACH", "60"))
NAME = re.compile(r"[a-z0-9][a-z0-9.-]*\.(html|js|jpg|woff2)")
TYPEN = {".html": "text/html; charset=utf-8", ".js": "text/javascript; charset=utf-8",
         ".jpg": "image/jpeg", ".woff2": "font/woff2"}


def server_adresse():
    adresse = os.environ.get("FAMILYHUB_SERVER") or Path("/etc/familyhub/server").read_text().strip()
    adresse = adresse.rstrip("/")
    return adresse if "://" in adresse else "http://" + adresse


def log(*teile):
    print(*teile, flush=True)


def schreiben(pfad, inhalt, rechte=0o644):
    """Erst daneben schreiben, dann umbenennen: Ein Stromausfall hinterlässt nie eine halbe Datei."""
    neu = pfad.with_name(pfad.name + ".neu")
    fd = os.open(neu, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, rechte)
    with os.fdopen(fd, "wb") as f:
        f.write(inhalt)
        f.flush()
        os.fsync(f.fileno())
    os.replace(neu, pfad)


class Lage:
    """Was der Browser wissen muss. Jede Änderung weckt die wartenden Browser-Verbindungen."""

    def __init__(self):
        self.wechsel = threading.Condition()
        self.nummer = 0
        self.code = None
        self.verbunden = False
        self.getrennt_seit = time.monotonic()
        self.zuletzt = 0
        self.stand = None
        try:
            alt = json.loads((ORDNER / "stand.json").read_text("utf-8"))
            if all((DATEIEN / n).is_file() for n in alt["stand"]["dateien"]):
                self.stand, self.zuletzt = alt["stand"], alt["zuletzt"]
        except (OSError, ValueError, KeyError, TypeError):
            pass

    def setzen(self, **werte):
        with self.wechsel:
            if werte.get("verbunden") is False and self.verbunden:
                self.getrennt_seit = time.monotonic()
            for k, v in werte.items():
                setattr(self, k, v)
            self.nummer += 1
            self.wechsel.notify_all()

    def bild(self):
        # kurze Aussetzer nicht anzeigen
        ok = self.verbunden or time.monotonic() - self.getrennt_seit < HINWEIS_NACH
        stand = self.stand
        if stand and not self.verbunden and time.monotonic() - self.getrennt_seit > OHNE_SERVER_AN:
            stand = {**stand, "schirm": True}
        return {"verbunden": ok, "zuletzt": self.zuletzt, "stand": stand, "code": self.code}


KOPPELSEITE = """<!doctype html><html lang="de" translate="no"><meta charset="utf-8"><meta name="google" content="notranslate"><title>FamilyHub</title>
<style>html,body{height:100%;margin:0;background:#14404c;color:#fff;font:4vmin sans-serif;cursor:none}
body{display:grid;place-content:center;text-align:center;gap:1em}b{font-size:4em;letter-spacing:.12em}</style>
<div>FamilyHub</div><b id="code">…</b><div id="text">Verbindung zum Server wird aufgebaut</div>
<script>
new EventSource("/ereignisse").addEventListener("lage", (e) => {
  const m = JSON.parse(e.data);
  if (m.stand) return location.reload();
  code.textContent = m.code ? m.code.slice(0, 3) + " " + m.code.slice(3) : "…";
  text.textContent = m.code ? "Diesen Code im Backend unter Displays eingeben" : "Verbindung zum Server wird aufgebaut";
});
</script></html>"""


class Lokal(BaseHTTPRequestHandler):
    lage = None
    protocol_version = "HTTP/1.1"

    def log_message(self, *args):
        pass

    def antwort(self, status, typ, inhalt):
        self.send_response(status)
        self.send_header("Content-Type", typ)
        self.send_header("Content-Length", str(len(inhalt)))
        self.send_header("Cache-Control", "no-cache")
        self.end_headers()
        self.wfile.write(inhalt)

    def do_GET(self):
        pfad = self.path.split("?")[0].lstrip("/")
        if pfad == "ereignisse":
            return self.ereignisse()
        if pfad == "":
            if self.lage.stand is None:
                return self.antwort(200, TYPEN[".html"], KOPPELSEITE.encode())
            pfad = "anzeige.html"
        try:
            if not NAME.fullmatch(pfad):
                raise OSError
            self.antwort(200, TYPEN[Path(pfad).suffix], (DATEIEN / pfad).read_bytes())
        except OSError:
            self.antwort(404, "text/plain", b"")

    def ereignisse(self):
        self.send_response(200)
        self.send_header("Content-Type", "text/event-stream")
        self.send_header("Cache-Control", "no-cache")
        self.end_headers()
        self.close_connection = True
        gesehen, alt = -1, None
        try:
            while True:
                with self.lage.wechsel:
                    if self.lage.nummer == gesehen:
                        self.lage.wechsel.wait(15)
                    gesehen = self.lage.nummer
                    text = json.dumps(self.lage.bild())
                # Kommentarzeile, wenn nichts neu ist: so fällt ein geschlossener Browser auf
                self.wfile.write(f"event: lage\ndata: {text}\n\n".encode() if text != alt else b": da\n\n")
                self.wfile.flush()
                alt = text
        except OSError:
            pass


class Bildschirm:
    """Dreht und schaltet. Auch dann richtig, wenn der Fernseher erst später eingeschaltet wird."""

    def __init__(self, lage):
        self.lage = lage
        self.da = bool(shutil.which("wlr-randr") and os.environ.get("WAYLAND_DISPLAY"))
        self.an = None

    def soll_an(self):
        """Ohne Server geht der Bildschirm nach 5 Minuten an und bleibt an."""
        getrennt = not self.lage.verbunden and time.monotonic() - self.lage.getrennt_seit > OHNE_SERVER_AN
        return getrennt or not self.lage.stand or self.lage.stand.get("schirm", True)

    def laufen(self):
        while self.da:
            nummer = self.lage.nummer
            an = self.soll_an()
            if an != self.an:
                self.schalten(an, (self.lage.stand or {}).get("cec", True))
                self.an = an
            if an and self.lage.stand:
                self.drehen(self.lage.stand.get("drehung", 0))
            with self.lage.wechsel:
                # Kam während des Schaltens schon etwas Neues, nicht erst warten
                if self.lage.nummer == nummer:
                    self.lage.wechsel.wait(20)

    def schalten(self, an, cec):
        """Schaltet den Fernseher per CEC (über das HDMI-Kabel) und das Bildsignal."""
        log("Bildschirm", "an" if an else "aus", "(CEC und Signal)" if cec else "(Signal)")
        if an:
            self.befehl("wlopm", "--on", "*")
        if cec:
            self.befehl("cec-client", "-s", "-d", "1", eingabe="on 0\n" if an else "standby 0\n")
        if not an:
            self.befehl("wlopm", "--off", "*")

    def drehen(self, grad):
        soll, name = str(grad) if grad else "normal", None
        for zeile in self.befehl("wlr-randr").splitlines():
            if zeile and not zeile[0].isspace():
                name = zeile.split()[0]
            elif name and (m := re.match(r"\s+Transform:\s*(\S+)", zeile)) and m[1] != soll:
                log(f"{name}: Drehung {m[1]} -> {soll}")
                self.befehl("wlr-randr", "--output", name, "--transform", soll)

    @staticmethod
    def befehl(*args, eingabe=None):
        try:
            e = subprocess.run(args, input=eingabe, capture_output=True, text=True, timeout=20)
            if e.returncode:
                log(args[0], "meldet Fehler", e.returncode, (e.stderr or e.stdout).strip()[-200:])
            return e.stdout
        except (OSError, subprocess.SubprocessError) as f:
            log("Befehl fehlgeschlagen:", args[0], f)
            return ""


def messwerte():
    """Last, freier Speicher, belegter Swap und Temperatur, auch für den Leistungstest."""
    werte = {}
    try:
        mem = {z.split(":")[0]: int(z.split()[1]) for z in open("/proc/meminfo")}
        werte["last"] = round(os.getloadavg()[1], 2)  # Mittel der letzten 5 Minuten
        werte["frei_mb"] = mem["MemAvailable"] // 1024
        werte["swap_mb"] = (mem["SwapTotal"] - mem["SwapFree"]) // 1024
        werte["grad"] = round(int(Path("/sys/class/thermal/thermal_zone0/temp").read_text()) / 1000)
    except (OSError, ValueError, KeyError, IndexError):
        pass
    return werte


class Verbindung:
    def __init__(self, lage):
        self.lage = lage
        self.server = server_adresse()
        self.schluesseldatei = ORDNER / "schluessel"
        self.aufgezeichnet = 0

    def abruf(self, pfad, daten=None):
        a = urllib.request.Request(self.server + pfad, method="GET" if daten is None else "POST")
        if daten is not None:
            a.data = json.dumps(daten).encode()
            a.add_header("Content-Type", "application/json")
        with urllib.request.urlopen(a, timeout=15) as r:
            return r.status, r.read()

    def koppeln(self):
        """Zeigt Codes an, bis einer im Backend eingegeben wurde."""
        while True:
            k = json.loads(self.abruf("/geraet/koppeln", {})[1])
            self.lage.setzen(code=k["code"], verbunden=True)
            log("Code zum Koppeln wird angezeigt")
            while True:
                time.sleep(2)
                try:
                    status, inhalt = self.abruf("/geraet/abholen", {"geheim": k["geheim"]})
                except urllib.error.HTTPError as f:
                    if f.code == 404:
                        break  # abgelaufen, neuen Code holen
                    raise
                if status == 200:
                    schreiben(self.schluesseldatei, json.loads(inhalt)["schluessel"].encode(), 0o600)
                    self.lage.setzen(code=None)
                    log("Gekoppelt")
                    return

    def vergessen(self):
        log("Der Server kennt dieses Gerät nicht mehr, neu koppeln")
        self.schluesseldatei.unlink(missing_ok=True)
        (ORDNER / "stand.json").unlink(missing_ok=True)
        self.lage.setzen(stand=None)

    def uebernehmen(self, stand):
        """Erst alle Dateien holen und prüfen, dann umschalten."""
        DATEIEN.mkdir(parents=True, exist_ok=True)
        for name, summe in stand["dateien"].items():
            if not NAME.fullmatch(name):
                raise ValueError(f"unerlaubter Dateiname {name!r}")
            ziel = DATEIEN / name
            if ziel.is_file() and hashlib.sha256(ziel.read_bytes()).hexdigest() == summe:
                continue
            inhalt = self.abruf(f"/anzeige/{name}")[1]
            if hashlib.sha256(inhalt).hexdigest() != summe:
                raise ValueError(f"{name}: Prüfsumme stimmt nicht")
            schreiben(ziel, inhalt)
        jetzt = int(time.time())
        schreiben(ORDNER / "stand.json", json.dumps({"stand": stand, "zuletzt": jetzt}).encode())
        self.lage.setzen(stand=stand, zuletzt=jetzt, verbunden=True)
        for alt in DATEIEN.iterdir():
            if alt.name not in stand["dateien"]:
                alt.unlink()

    def aufzeichnen(self, werte):
        """Alle 5 Minuten eine Zeile für den Leistungstest, höchstens rund 1 MB."""
        if time.monotonic() - self.aufgezeichnet < 300 and self.aufgezeichnet:
            return
        self.aufgezeichnet = time.monotonic()
        datei = ORDNER / "messwerte.csv"
        if datei.exists() and datei.stat().st_size > 1_000_000:
            datei.unlink()
        with open(datei, "a") as f:
            f.write(";".join([time.strftime("%Y-%m-%d %H:%M"), *(f"{k}={v}" for k, v in werte.items())]) + "\n")

    def halten(self):
        kopf = {"Authorization": "Bearer " + self.schluesseldatei.read_text().strip()}
        ziel = self.server.replace("http", "ws", 1) + "/geraet/verbindung"
        # Zeitüberschreitung merkt auch Verbindungen, die ohne Abmeldung weg sind (WLAN)
        with connect(ziel, additional_headers=kopf, open_timeout=15, close_timeout=3) as ws:
            log("Verbunden mit", self.server)
            naechstes, antwort = 0, time.monotonic()
            while True:
                jetzt = time.monotonic()
                if jetzt - antwort > 2.5 * TAKT:
                    raise TimeoutError("keine Antwort vom Server")
                if jetzt >= naechstes:
                    werte = messwerte()
                    self.aufzeichnen(werte)
                    ws.send(json.dumps({"typ": "lebenszeichen", "werte": werte}))
                    naechstes = jetzt + TAKT
                try:
                    m = json.loads(ws.recv(timeout=max(0.1, naechstes - time.monotonic())))
                except TimeoutError:
                    continue
                antwort = time.monotonic()
                if m.get("typ") == "stand":
                    self.uebernehmen(m["stand"])
                    antwort = time.monotonic()
                elif m.get("typ") == "werte" and self.lage.stand:
                    # Messwerte kommen oft: nur weitergeben, nicht auf die SD-Karte schreiben
                    s = self.lage.stand
                    self.lage.setzen(stand={**s, "daten": {**s["daten"], "werte": m["werte"]}}, zuletzt=int(time.time()))
                else:
                    self.lage.zuletzt = int(time.time())

    def laufen(self):
        pause = 1
        while True:
            beginn = time.monotonic()
            try:
                if self.schluesseldatei.exists():
                    self.halten()
                else:
                    self.koppeln()
                    pause = 1
                    continue
            except InvalidStatus as f:
                log("Server lehnt ab:", f.response.status_code)
                if f.response.status_code == 401:
                    self.vergessen()
            except ConnectionClosed as f:
                log("Verbindung geschlossen:", f)
                if f.rcvd and f.rcvd.code == 4401:
                    self.vergessen()
            except Exception as f:  # der Dienst muss jede Störung überleben
                log("Störung:", type(f).__name__, f)
            self.lage.setzen(verbunden=False, code=None)
            if time.monotonic() - beginn > 60:
                pause = 1
            time.sleep(pause * random.uniform(0.8, 1.2))
            pause = min(pause * 2, 60)


if __name__ == "__main__":
    ORDNER.mkdir(parents=True, exist_ok=True)
    Lokal.lage = lage = Lage()
    lokal = ThreadingHTTPServer(("127.0.0.1", PORT), Lokal)
    lokal.daemon_threads = True
    threading.Thread(target=lokal.serve_forever, daemon=True).start()
    threading.Thread(target=Bildschirm(lage).laufen, daemon=True).start()
    Verbindung(lage).laufen()
