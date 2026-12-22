# Bildschirmfotos für die Anleitung, ausschließlich mit erfundenen Daten (Wetter: Berlin).
# Ergebnis nach docs/bilder/ kopieren.
import datetime, http.server, threading
from email.utils import format_datetime

heute = datetime.date.today()
T = lambda n: (heute + datetime.timedelta(n)).strftime("%Y%m%d")
um = lambda n, h, d=1, extra="": f"DTSTART;TZID=Europe/Berlin:{T(n)}T{h}00\r\nDTEND;TZID=Europe/Berlin:{T(n)}T{int(h[:2]) + d:02}{h[2:]}00{extra}"
ganz = lambda n, d=1, extra="": f"DTSTART;VALUE=DATE:{T(n)}\r\nDTEND;VALUE=DATE:{T(n + d)}{extra}"
W, W2 = "\r\nRRULE:FREQ=WEEKLY", "\r\nRRULE:FREQ=WEEKLY;INTERVAL=2"
KAL = {
    "familie": [(um(0, "2330", 0), "Plätzchen aus dem Ofen holen", ""), (um(1, "1530", 2), "Zahnarzt Mia", "Praxis am Markt"), (um(3, "1800", 3), "Essen bei Oma", ""),
                (ganz(5), "Geburtstag Paul", ""), (ganz(9, 4), "Urlaub an der See", "Ferienhaus"), (um(16, "1000"), "Autowerkstatt", ""), (um(20, "1900", 2), "Kinoabend", "")],
    "verein": [(um(0, "2300", 0, W), "Training Handball", "Sporthalle"), (um(12, "1930"), "Elternabend", "Klassenraum 2b"), (um(18, "1400", 4), "Heimspiel", "Sporthalle")],
    "abfall": [(ganz(1, 1, W2), "Restabfall", ""), (ganz(8, 1, W2), "Papiertonne", "")],
}
NEWS = [("Stadt eröffnet neuen Radweg am Fluss", "Der Weg ist vier Kilometer lang und durchgehend beleuchtet."), ("Museum zeigt Funde aus der Römerzeit", "Kinder können an einer eigenen Grabungsstelle mitmachen."),
        ("Mehr Störche als im Vorjahr gezählt", "Vor allem feuchte Wiesen helfen den Tieren."), ("Heimmannschaft dreht Spiel in der Nachspielzeit", "Drei Tore fielen in den letzten zehn Minuten."),
        ("Bücherei verlängert ihre Öffnungszeiten", "Samstags ist nun bis 16 Uhr geöffnet."), ("Schulgarten gewinnt Umweltpreis", "Das Preisgeld fließt in ein neues Gewächshaus."),
        ("Neuer Nachtzug verbindet drei Hauptstädte", "Tickets gibt es ab dem Frühjahr.")]


class K(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        n = self.path.strip("/")
        if n == "rss":
            z = datetime.datetime.now(datetime.timezone.utc)
            t = "<rss><channel>" + "".join(f"<item><title>{a}</title><description>{b}</description><pubDate>{format_datetime(z - datetime.timedelta(minutes=17 + 53 * i))}</pubDate></item>" for i, (a, b) in enumerate(NEWS)) + "</channel></rss>"
        else:
            t = "BEGIN:VCALENDAR\r\n" + "".join(f"BEGIN:VEVENT\r\nUID:{n}{i}\r\n{d}\r\nSUMMARY:{s}\r\nLOCATION:{o}\r\nEND:VEVENT\r\n" for i, (d, s, o) in enumerate(KAL[n])) + "END:VCALENDAR"
        self.send_response(200); self.end_headers(); self.wfile.write(t.encode())
    def log_message(self, *a): pass


threading.Thread(target=http.server.ThreadingHTTPServer(("127.0.0.1", 9111), K).serve_forever, daemon=True).start()
with sync_playwright() as p:
    c = p.chromium.launch(executable_path="/usr/bin/chromium", args=["--no-sandbox"]).new_context(device_scale_factor=2, locale="de-DE", color_scheme="light")
    a = c.new_page(); a.set_viewport_size({"width": 1280, "height": 860}); a.goto(S)
    foto = lambda s, n: s.screenshot(path=f"/tmp/bild/{n}.jpg", type="jpeg", quality=82)
    for n, w in (("name", "anna"), ("passwort", "probe-passwort"), ("wiederholung", "probe-passwort")): a.fill(f"[name={n}]", w)
    a.click("button.haupt"); a.goto(S + "/quellen"); a.wait_for_selector(".phx-connected")

    def neu(art, **f):
        b = f"[id^=neu-{art}-]"
        for k, w in f.items(): a.select_option(f"{b} [name={k}]", w) if k == "anbieter" else a.fill(f"{b} [name={k}]", w)
        a.click(f"{b} button.haupt"); assert bis(lambda: a.input_value(f"{b} [name=name]") == "", 20), a.inner_text("main")

    for n, l, farbe, an in (("Familie", "familie", "#4d97d1", "iCloud"), ("Verein und Schule", "verein", "#9a6bc0", "Google"), ("Abfall", "abfall", "#c98a2b", "ICS-Link")):
        neu("kalender", anbieter=an, name=n, link=f"http://127.0.0.1:9111/{l}", farbe=farbe)
    neu("meldungen", name="Stadtanzeiger", link="http://127.0.0.1:9111/rss"); neu("wlan", name="Gäste bei Familie Beispiel", passwort="willkommen-zuhause")
    a.fill("#neu-wetter [name=ort]", "Berlin"); a.click("#neu-wetter button"); a.click("[phx-click=ort_nehmen] >> nth=0", timeout=20000); bis(lambda: "in Berlin" in a.inner_text(".meldung"), 20)
    a.reload(); a.wait_for_selector(".phx-connected"); time.sleep(.5); foto(a, "quellen")
    a.goto(S + "/displays"); a.wait_for_selector(".phx-connected"); a.fill("#im-browser input", "Küche"); a.click("#im-browser button"); a.wait_for_selector("text=Im Browser öffnen")
    tv = c.browser.new_context(device_scale_factor=1, locale="de-DE", storage_state=c.storage_state()).new_page(); tv.set_viewport_size({"width": 1080, "height": 1920}); tv.goto(S + "/bildschirm/1"); tv.wait_for_selector(".phx-connected")
    a.goto(S); a.wait_for_selector(".griff")
    st = {"groesse": 100, "farbe": "#ffffff", "flaeche": "#000000", "deckkraft": 0, "ausrichtung": "left"}
    m = lambda modul, x, y, b, h, **e: {"modul": modul, "x": x, "y": y, "b": b, "h": h, "einstellungen": e, "stil": st}
    A = [m("uhr", 1, 1, 17, 6), m("kalender", 1, 8, 16, 28), m("wetter", 18, 1, 11, 6, tage=0), m("wetter", 18, 8, 17, 8, jetzt=False, gefuehlt=False), m("wlan", 29, 1, 6, 6), m("nachrichten", 18, 18, 17, 18), m("kalender", 1, 38, 34, 25, ansicht="Monat", wochen=4)]
    a.evaluate("(m) => new Promise((r) => Object.values(window.liveSocket.main.viewHooks)[0].pushEvent('speichern', {layouts: [{id: 1, module: m}]}, r))", A)
    bis(lambda: tv.locator("#bildschirm-buehne > [data-id]").count() == 7); time.sleep(4); foto(tv, "display")
    a.reload(); a.wait_for_selector(".griff"); time.sleep(1.5); a.click(".ml >> nth=1 >> button >> nth=0"); time.sleep(.5); foto(a, "editor")
    a.goto(S + "/bilder"); a.wait_for_selector(".phx-connected"); a.evaluate("document.querySelectorAll('.gal img').forEach(i => i.loading = 'eager')")
    bis(lambda: a.evaluate("[...document.querySelectorAll('.gal img')].every(i => i.complete && i.naturalWidth)"), 30); time.sleep(.3); foto(a, "bilder")
    a.goto(S + "/displays"); a.wait_for_selector(".phx-connected"); a.locator("[name=mqtt_an][type=checkbox]").check(); a.wait_for_selector("[name=thema]"); a.locator("[name=ruhe][type=checkbox]").check(); time.sleep(1); a.set_viewport_size({"width": 1280, "height": 1000}); time.sleep(.5); foto(a, "displays")
    ok("fertig", True)
