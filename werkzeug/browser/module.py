# Alle Module mit echten, öffentlichen Quellen, dazu ein eigener Kalender mit Serien
import datetime, http.server, json, threading

heute = datetime.date.today()
t = lambda n: (heute + datetime.timedelta(n)).strftime("%Y%m%d")
EV = [
    (f"DTSTART;TZID=Europe/Berlin:{t(-14)}T235000\nDTEND;TZID=Europe/Berlin:{t(-14)}T235500\nRRULE:FREQ=WEEKLY", "Training Kinderturnen", "Sporthalle"),
    (f"DTSTART;VALUE=DATE:{t(1)}\nRRULE:FREQ=WEEKLY;INTERVAL=2", "Restabfall", ""),
    (f"DTSTART;TZID=Europe/Berlin:{t(1)}T153000\nDTEND;TZID=Europe/Berlin:{t(1)}T170000", "Plätzchen backen <b>mit</b> Oma", ""),
    (f"DTSTART;VALUE=DATE:{t(3)}\nDTEND;VALUE=DATE:{t(6)}", "Besuch aus Köln", "zu Hause"),
    *[(f"DTSTART;TZID=Europe/Berlin:{t(8)}T{h}0000", f"Voller Tag {h}", "") for h in range(10, 20)],
]
ICS = "BEGIN:VCALENDAR\r\n" + "".join(f"BEGIN:VEVENT\r\nUID:{i}\r\n" + d.replace("\n", "\r\n") + f"\r\nSUMMARY:{n}\r\nLOCATION:{o}\r\nEND:VEVENT\r\n" for i, (d, n, o) in enumerate(EV)) + "END:VCALENDAR"


class K(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        self.send_response(200); self.end_headers(); self.wfile.write(ICS.encode())
    def log_message(self, *a): pass


threading.Thread(target=http.server.HTTPServer(("127.0.0.1", 9111), K).serve_forever, daemon=True).start()

with sync_playwright() as p:
    c, a = angemeldet(p)
    a.goto(S + "/quellen"); a.wait_for_selector(".phx-connected")

    def quelle(art, titel, **felder):
        f = f"[id^=neu-{art}-]"
        for k, w in felder.items():
            a.select_option(f"{f} [name={k}]", w) if k == "anbieter" else a.fill(f"{f} [name={k}]", w)
        a.click(f"{f} button.haupt")
        ok(f"{titel}: " + (a.inner_text(".meldung") if bis(lambda: a.locator(".meldung").count() and a.locator(f"{f} button.haupt").is_enabled(), 30) else str(a.locator(".fehlertext").all_inner_texts()) + open("/tmp/server.log").read()[-900:]), a.locator(".meldung").count() == 1)

    quelle("kalender", "eigener Kalender", name="Familie", link="http://127.0.0.1:9111/k.ics", anbieter="ICS-Link")
    quelle("kalender", "Feiertage", name="Feiertage", link="https://www.thunderbird.net/media/caldata/autogen/GermanHolidays.ics", farbe="#4c9a68")
    quelle("meldungen", "Spiegel", name="Spiegel", link="https://www.spiegel.de/schlagzeilen/tops/index.rss")
    quelle("wlan", "WLAN", name="Testnetz", passwort="nur-ein-test")
    a.fill("#neu-wetter [name=ort]", "Berlin"); a.click("#neu-wetter button"); a.click("[phx-click=ort_nehmen] >> nth=0", timeout=20000)
    ok("Wetter", bis(lambda: "in Berlin" in a.inner_text(".meldung"), 20))
    a.screenshot(path="/tmp/bild/quellen.png", full_page=True)

    tv = bildschirm(c, a)
    a.goto(S); a.wait_for_selector(".griff")
    namen = [x.split("\n")[0] for x in a.locator(".auswahl button").all_inner_texts()]
    print("     Module:", namen)
    # Layout direkt speichern
    st = {"groesse": 100, "farbe": "#ffffff", "flaeche": "#000000", "deckkraft": 0, "ausrichtung": "left"}
    m = lambda modul, x, y, b, h, **e: {"modul": modul, "x": x, "y": y, "b": b, "h": h, "einstellungen": e, "stil": st}
    A = [m("uhr", 1, 1, 17, 6), m("kalender", 1, 8, 16, 26), m("wetter", 18, 1, 11, 6, tage=0), m("wetter", 18, 7, 17, 9, jetzt=False, gefuehlt=False),
         m("wlan", 29, 1, 6, 6), m("nachrichten", 18, 17, 17, 17), m("kalender", 1, 35, 34, 28, ansicht="Monat")]
    B = [m("text", 1, 1, 34, 3, text="Zeile eins\n<b>kein HTML</b>"), m("kalender", 1, 5, 34, 28, ansicht="Woche"), m("wetter", 1, 35, 34, 14, tage=7, ort=True), m("nachrichten", 1, 50, 34, 13, anzahl=3)]

    def zeige(module, bild):
        a.evaluate("""(m) => new Promise((r) => { const h = Object.values(window.liveSocket.main.viewHooks)[0]; h.pushEvent("speichern", {layouts: [{id: 1, module: m}]}, r); })""", module)
        ok(f"{bild}: alle Module da", bis(lambda: tv.locator("#bildschirm-buehne > [data-id]").count() == len(module)))
        time.sleep(1); tv.screenshot(path=f"/tmp/bild/{bild}.png")

    zeige(A, "tv-alltag"); zeige(B, "tv-breit")
    leer = tv.evaluate("[...document.querySelectorAll('#bildschirm-buehne > [data-id] > *')].filter(e => !e.shadowRoot?.textContent.trim()).map(e => e.localName)")
    ok(f"kein Modul leer {leer}", not leer)
    ok("Text aus Daten wird nie HTML", tv.evaluate("[...document.querySelectorAll('#bildschirm-buehne > [data-id] > *')].every(e => ![...e.shadowRoot.querySelectorAll('b')].some(b => ['mit','kein HTML'].includes(b.textContent)))"))
    print("Fehler:", fehler)
