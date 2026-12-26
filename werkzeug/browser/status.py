# Statusleiste mit einem nachgestellten Home Assistant: Fenster, Alarmanlage, Messwerte, Ausfall
import http.server, json, threading

F = ["Bad", "Küche", "Schlafzimmer", "Esszimmer", "Kinderzimmer"]
Z = {f"binary_sensor.f{i}": ["off", "", f"Fenster {n}", "window"] for i, n in enumerate(F)}
Z |= {"alarm_control_panel.haus": ["disarmed", "", "Alarm", ""], "sensor.netz": ["432", "W", "Netzbezug", "power"]}
weg = set()


class HA(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        x = lambda i: {"entity_id": i, "state": Z[i][0], "attributes": {"unit_of_measurement": Z[i][1], "friendly_name": Z[i][2], "device_class": Z[i][3]}}
        i = self.path.rsplit("/", 1)[-1]
        s, d = (200, [x(i) for i in Z]) if self.path == "/api/states" else (200, {"message": "ok"}) if self.path == "/api/" else (200, x(i)) if i in Z and i not in weg else (404, {})
        self.send_response(s); self.send_header("Content-Type", "application/json"); self.end_headers(); self.wfile.write(json.dumps(d).encode())
    def log_message(self, *a): pass


threading.Thread(target=http.server.ThreadingHTTPServer(("127.0.0.1", 8123), HA).serve_forever, daemon=True).start()
with sync_playwright() as p:
    c, a = angemeldet(p)
    tv = bildschirm(c, a)
    a.goto(S + "/quellen"); a.wait_for_selector(".phx-connected")
    a.fill("#ha-verbinden [name=url]", "127.0.0.1:8123"); a.fill("#ha-verbinden [name=token]", "gut"); a.click("#ha-verbinden button")
    ok("verbunden", bis(lambda: "verbunden mit" in a.inner_text("#home-assistant")))
    a.fill("#ha-suchen [name=text]", "netz"); a.click("#ha-suchen button"); a.click(".treffer >> nth=0"); a.wait_for_selector(".treffer", state="detached")
    for t, n in (("fenster", 5), ("alarm", 1)):
        a.fill("#ha-zsuchen [name=text]", t); a.click("#ha-zsuchen button")
        ok(f"{n} Treffer für {t}", bis(lambda: a.locator(".treffer").count() == n))
        for k in range(n):
            a.click(".treffer >> nth=0"); bis(lambda: a.locator(".treffer").count() == n - k - 1)
    ok("alle eingetragen", bis(lambda: a.locator("[id^=zustandform-]").count() == 6))
    a.locator("#home-assistant").screenshot(path="/tmp/bild/status-quelle.png")

    a.goto(S); a.wait_for_selector(".griff")
    ok("im Editor angeboten", "Statusleiste" in a.inner_text(".auswahl"))
    st = {"groesse": 82, "farbe": "#ffffff", "flaeche": "#000000", "deckkraft": 0, "ausrichtung": "left"}
    def zeige(**e):
        m = [{"modul": "uhr", "x": 1, "y": 1, "b": 17, "h": 6, "stil": st, "einstellungen": {}}, {"modul": "status", "x": 0, "y": 62, "b": 36, "h": 2, "stil": st, "einstellungen": e}]
        a.evaluate("(m) => new Promise((r) => Object.values(window.liveSocket.main.viewHooks)[0].pushEvent('speichern', {layouts: [{id: 1, module: m}]}, r))", m)
    text = lambda: tv.evaluate("[...(document.querySelector('kd-status')?.shadowRoot.querySelectorAll('.p') ?? [])].map(e => e.textContent).join('|')")
    def soll(name, t, s=15):
        ok(name, bis(lambda: text() == t, s)) or print("     ist:", text())
    foto = lambda n: tv.screenshot(path=f"/tmp/bild/status-{n}.png", clip={"x": 0, "y": 1700, "width": 1080, "height": 220})
    zeige(); soll("alles zu, ohne Messwerte", "Alle Fenster zu")
    zeige(werte=None); soll("mit Messwert", "Alle Fenster zu|432 W"); foto("zu")
    tv.evaluate("window.marke = 1")
    symbol = lambda: tv.evaluate("document.querySelector('kd-status').shadowRoot.querySelector('svg').innerHTML")
    zu = symbol()
    Z["binary_sensor.f0"][0] = Z["binary_sensor.f2"][0] = "on"; soll("zwei offen, mit Namen", "Offen: Bad, Schlafzimmer|432 W")
    ok("offenes Fenster hat ein eigenes Symbol", symbol() != zu)
    Z["alarm_control_panel.haus"][0] = "armed_home"; soll("Alarmanlage aktiv", "Offen: Bad, Schlafzimmer|Alarmanlage aktiv|432 W"); foto("offen")
    Z["binary_sensor.f1"][0] = Z["binary_sensor.f3"][0] = "on"; soll("ab vier die Anzahl", "4 offen|Alarmanlage aktiv|432 W")
    ok("ohne Neuladen", tv.evaluate("window.marke === 1"))
    for i in range(5): Z[f"binary_sensor.f{i}"][0] = "off"
    Z["alarm_control_panel.haus"][0] = "disarmed"; soll("wieder alles zu", "Alle Fenster zu|432 W")
    zeige(alles_zu=False, werte=[]); soll("auf Wunsch leer", "")
    zeige(); Z["binary_sensor.f4"][0] = "unavailable"; time.sleep(12); ok("kurzer Aussetzer wird überbrückt", text() == "Alle Fenster zu")
    tv.evaluate("""() => { const e = document.querySelector('kd-status'); const f = Date.now; Date.now = () => f() + 6 * 60000; e.connectedCallback(); }""")
    ok("veraltet: keine falsche Entwarnung", text() == "Keine aktuellen Daten")
    # alle Symbole auf einem Bild
    tv.evaluate("""() => { const z = (n, i) => ({ id: i, name: n, art: "Zustand", symbol: n, farbe: "#ffffff", aktiv: true });
      const N = ["Fenster", "Fenster offen", "Tür", "Schild", "Waschmaschine", "Spülmaschine", "Glocke", "Licht", "Haus", "Blitz", "Sonne", "Batterie", "Thermometer", "Tropfen", "Flamme", "Auto"];
      document.body.innerHTML = ""; document.body.style.cssText = "background:#2b3340;color:#fff;font-size:44px;overflow:auto";
      for (let i = 0; i < N.length; i += 3) { const e = document.createElement("kd-status"); e.style.height = "100px"; document.body.append(e);
        e.zustand = { einstellungen: {}, daten: { zeit: new Date(Date.now()).toISOString(), werte: [], zustaende: N.slice(i, i + 3).map(z) } }; } }""")
    ok("alle Symbole gezeichnet", tv.evaluate("[...document.querySelectorAll('kd-status')].reduce((n, e) => n + e.shadowRoot.querySelectorAll('svg').length, 0)") == 16)
    tv.screenshot(path="/tmp/bild/status-symbole.png", clip={"x": 0, "y": 0, "width": 1080, "height": 620})
    print("Fehler:", fehler)
