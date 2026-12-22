# Offene Verwaltungsseiten dürfen nach einem Neustart des Servers keine Einstellungen verändern.
# LiveView schickt Formulare beim Wiederverbinden sonst noch einmal ab, auch veraltete.
import sqlite3


def zeile():
    d = sqlite3.connect("file:/tmp/daten/familyhub.db?mode=ro", uri=True)
    return d.execute("select mqtt_an, thema, ruhe, ruhe_von, name, updated_at from displays where id = 1").fetchone()


def neustart():
    global srv
    srv.terminate(); srv.wait()
    srv = server()


with sync_playwright() as p:
    c, a = angemeldet(p)
    tv = bildschirm(c, a); tv.close()
    zu = lambda s: bis(lambda: s.locator(".phx-connected").count() == 1 and s.evaluate("liveSocket.isConnected()"), 40)
    mqtt = "[name=mqtt_an][type=checkbox]"
    a.locator(mqtt).check(); a.wait_for_selector("[name=thema]")
    a.fill("[name=thema]", "Dashboard/monitor"); a.press("[name=thema]", "Tab"); bis(lambda: zeile()[1] == "Dashboard/monitor")
    soll = zeile(); ok(f"eingeschaltet {soll}", soll[0] == 1)

    time.sleep(1.2); neustart(); zu(a); time.sleep(2)
    ok(f"Seite, auf der geschaltet wurde: {zeile()}", zeile() == soll)

    a.reload(); zu(a); time.sleep(1.2); neustart(); zu(a); time.sleep(2)
    ok(f"frisch geladene Seite: {zeile()}", zeile() == soll)

    # Zweites Gerät schläft mit altem Stand, zum Beispiel ein Handy
    a.locator(mqtt).uncheck(); bis(lambda: zeile()[0] == 0)
    b = neue_seite(c); b.goto(S + "/displays"); zu(b)
    b.locator("[name=drehung]").focus()
    b.evaluate("liveSocket.disconnect()"); time.sleep(.5)
    a.locator(mqtt).check(); bis(lambda: zeile()[0] == 1); soll = zeile(); time.sleep(1.2)
    b.evaluate("liveSocket.connect()"); zu(b); time.sleep(2)
    ok(f"zweites Gerät mit altem Stand wacht auf: {zeile()}", zeile() == soll)
    ok("und zeigt danach den richtigen Stand", b.locator(mqtt).is_checked())
