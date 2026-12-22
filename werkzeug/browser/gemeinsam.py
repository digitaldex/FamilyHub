# Vorspann für die Browser-Prüfungen: startet den Server frisch und meldet sich an.
# test.sh setzt diese Datei vor das jeweilige Skript.
import os, subprocess, time
from playwright.sync_api import sync_playwright

S = "http://localhost:8090"
fehler = []


def server():
    p = subprocess.Popen("exec mix run --no-halt", shell=True, cwd="/app", env={**os.environ, "MIX_ENV": "prod", "DATEN": "/tmp/daten"},
                         stdout=open("/tmp/server.log", "w"), stderr=subprocess.STDOUT)
    while subprocess.run("curl -sf localhost:8090/gesund", shell=True, capture_output=True).returncode:
        time.sleep(.4)
    return p


def ok(name, gut):
    print("ok  " if gut else "FAIL", name, flush=True)


def bis(f, s=10):
    ende = time.time() + s
    while time.time() < ende:
        try:
            if f():
                return True
        except Exception:
            pass
        time.sleep(.1)
    return False


def neue_seite(c, b=1280, h=900):
    s = c.new_page()
    s.set_viewport_size({"width": b, "height": h})
    s.on("pageerror", lambda e: fehler.append(str(e)))
    s.on("console", lambda m: m.type == "error" and fehler.append(m.text))
    return s


def angemeldet(p):
    c = p.chromium.launch(executable_path="/usr/bin/chromium", args=["--no-sandbox"]).new_context()
    a = neue_seite(c)
    a.goto(S)
    for n, w in (("name", "a"), ("passwort", "probe-passwort"), ("wiederholung", "probe-passwort")):
        a.fill(f"[name={n}]", w)
    a.click("button.haupt")
    a.wait_for_selector(".phx-connected")
    return c, a


def bildschirm(c, a):
    a.goto(S + "/displays")
    a.wait_for_selector(".phx-connected")
    a.fill("#im-browser input", "Testmonitor")
    a.click("#im-browser button")
    a.wait_for_selector("text=Im Browser öffnen")
    tv = neue_seite(c, 1080, 1920)
    tv.goto(S + "/bildschirm/1")
    tv.wait_for_selector(".phx-connected")
    return tv


subprocess.run("pkill -f 'mix run'; rm -rf /tmp/daten", shell=True)
srv = server()
