# Messwerte aus einem nachgestellten Home Assistant: einrichten, anzeigen, laufend aktualisieren, Ausfall
import http.server, json, re, threading

Z = {"sensor.haus_leistung": ["432.4", "W", "Haus Leistung"], "sensor.aussen": ["-3.6", "°C", "Außentemperatur"]}
offen = [True]
abrufe = []


class HA(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        abrufe.append(self.path)
        gut = self.headers.get("Authorization") == "Bearer gut"
        x = lambda i: {"entity_id": i, "state": Z[i][0], "attributes": {"unit_of_measurement": Z[i][1], "friendly_name": Z[i][2]}}
        i = self.path.rsplit("/", 1)[-1]
        s, d = (503, {}) if not offen[0] else (401, {}) if not gut else (200, [x(i) for i in Z]) if self.path == "/api/states" else (200, {"message": "ok"}) if self.path == "/api/" else (200, x(i)) if i in Z else (404, {})
        self.send_response(s); self.send_header("Content-Type", "application/json"); self.end_headers(); self.wfile.write(json.dumps(d).encode())
    def log_message(self, *a): pass


threading.Thread(target=http.server.ThreadingHTTPServer(("127.0.0.1", 8123), HA).serve_forever, daemon=True).start()
with sync_playwright() as p:
    c, a = angemeldet(p)
    tv = bildschirm(c, a)
    a.goto(S + "/quellen"); a.wait_for_selector(".phx-connected")
    a.fill("#ha-verbinden [name=url]", "127.0.0.1:8123"); a.fill("#ha-verbinden [name=token]", "falsch"); a.click("#ha-verbinden button")
    ok("falscher Schlüssel erklärt", bis(lambda: "lehnt den Zugangsschlüssel ab" in a.inner_text("#home-assistant")))
    a.fill("#ha-verbinden [name=token]", "gut"); a.click("#ha-verbinden button"); ok("verbunden", bis(lambda: "verbunden mit" in a.inner_text("#home-assistant")))
    for t in ("haus", "außen"):
        a.fill("#ha-suchen [name=text]", t); a.click("#ha-suchen button"); a.click(".treffer >> nth=0"); a.wait_for_selector(".treffer", state="detached")
    ok("zwei Werte mit Stand", bis(lambda: "jetzt 432,4 W" in a.inner_text("#home-assistant") and "jetzt -3,6 °C" in a.inner_text("#home-assistant")))
    a.fill("#wertform-1 [name=grenze]", "2000"); a.locator("#wertform-1 [name=grenze]").blur(); a.select_option("#wertform-2 [name=stellen]", "1"); time.sleep(.5)
    a.locator("#home-assistant").screenshot(path="/tmp/bild/ha-quelle.png")
    a.goto(S); a.wait_for_selector(".griff")
    st = {"groesse": 100, "farbe": "#ffffff", "flaeche": "#000000", "deckkraft": 0, "ausrichtung": "left"}
    M = [{"modul": "uhr", "x": 1, "y": 1, "b": 17, "h": 6, "stil": st, "einstellungen": {}}, {"modul": "werte", "x": 1, "y": 8, "b": 17, "h": 2, "stil": st, "einstellungen": {}}, {"modul": "wetter", "x": 18, "y": 1, "b": 17, "h": 14, "stil": st, "einstellungen": {"fuehler": 2}}]
    a.evaluate("(m) => new Promise((r) => Object.values(window.liveSocket.main.viewHooks)[0].pushEvent('speichern', {layouts: [{id: 1, module: m}]}, r))", M)
    text = lambda: tv.evaluate("document.querySelector('kd-werte')?.shadowRoot.querySelector('.w').textContent ?? ''")
    ok("Pillen auf dem Display", bis(lambda: text() == "432 W-3,6 °C")); print("    ", text())
    a.reload(); a.wait_for_selector(".griff"); a.click(".ml >> nth=1 >> button >> nth=0"); ok("Editor bietet die Werte an", a.locator(".rechts label.q", has_text="Haus Leistung").count() == 1)
    a.click("text=Fertig"); a.click(".ml >> nth=2 >> button >> nth=0"); ok("Wetter bietet Fühler an", "Wetterdienst" in a.inner_text(".rechts") and "Außentemperatur" in a.inner_text(".rechts"))
    tv.evaluate("window.marke = 1"); Z["sensor.haus_leistung"][0] = "2350.9"; t = time.time()
    ok("neuer Wert kommt von selbst", bis(lambda: "2.351" in text(), 15)); print("     nach", round(time.time() - t, 1), "s")
    ok("ohne Neuladen, über der Grenze farbig", tv.evaluate("window.marke === 1 && getComputedStyle(document.querySelector('kd-werte').shadowRoot.querySelector('.p')).color === 'rgb(255, 181, 71)'"))
    tv.screenshot(path="/tmp/bild/ha-tv.png", clip={"x": 0, "y": 0, "width": 1080, "height": 520})
    offen[0] = False; time.sleep(12); ok("Ausfall: letzter Wert bleibt zunächst", "2.351" in text())
    tv.evaluate("""() => { const e = document.querySelector('kd-werte'); const f = Date.now; Date.now = () => f() + 6 * 60000; e.connectedCallback(); }"""); ok("nach 5 Minuten: Strich statt altem Wert", text() == "––")
    a.goto(S + "/quellen"); a.wait_for_selector(".phx-connected"); ok("Grund im Backend", bis(lambda: "Fehler (503)" in a.inner_text("#home-assistant")))
    offen[0] = True; ok("kommt von selbst zurück", bis(lambda: "verbunden mit" in a.inner_text("#home-assistant"), 25))
    ok("nur gelesen, nur Gewähltes", all(re.fullmatch(r"/api/(states(/sensor\.(haus_leistung|aussen))?)?", x) for x in abrufe)); print("Fehler:", fehler)
