# Nachrichten scrollen nur, wenn nicht alles passt, und lesen nach einer Aktualisierung weiter
with sync_playwright() as p:
    c, a = angemeldet(p)
    s = neue_seite(c, 600, 700)
    s.goto(S + "/anmelden"); s.set_content("<div id=k style='width:500px;height:400px;font-size:28px'></div>")
    s.add_script_tag(url="/anzeige/kd-nachrichten.js", type="module"); s.wait_for_function("!!customElements.get('kd-nachrichten')")
    s.evaluate("""() => { window.e = document.createElement('kd-nachrichten'); k.append(e);
      window.setze = (n, mehr = {}) => e.zustand = {einstellungen: {anzahl: 30, text: true, quelle: true, scrollen: true, tempo: 'Schnell', ...mehr}, sprache: 'de', zeitzone: 'Europe/Berlin',
        daten: Array.from({length: n}, (_, i) => ({titel: 'Meldung ' + i, text: 'Text dazu', quelle: 'Q', zeit: null}))};
      window.band = () => e.shadowRoot.querySelector('.w').firstElementChild;
      window.y = () => new DOMMatrix(getComputedStyle(band()).transform).m42;
      window.anim = () => band().getAnimations()[0]; }""")
    s.evaluate("setze(3)"); time.sleep(.3); ok("3 Meldungen passen: steht still", s.evaluate("!anim() && band().lastElementChild.hidden"))
    s.evaluate("setze(20)"); time.sleep(.5); ok("20 Meldungen: wartet am Anfang", s.evaluate("!!anim() && y() === 0"))
    s.evaluate("anim().currentTime = 9000"); y1 = s.evaluate("y()"); time.sleep(1); y2 = s.evaluate("y()"); ok(f"läuft nach oben ({y1:.0f} -> {y2:.0f})", 30 < y1 - y2 < 50)
    s.evaluate("setze(21)"); y3 = s.evaluate("y()"); ok(f"neue Meldungen: liest weiter ({y3:.0f})", abs(y3 - y2) < 12)
    s.evaluate("anim().currentTime = anim().effect.getTiming().duration + anim().effect.getTiming().delay - 5"); r = s.evaluate("[y(), band().firstElementChild.offsetHeight, band().lastElementChild.offsetHeight]")
    ok(f"nahtlos: Kopie steht am Ende genau oben {r}", abs(r[0] + r[1]) < 2 and r[1] == r[2])
    s.evaluate("setze(20, {scrollen: false})"); time.sleep(.3); ok("abgeschaltet: steht, nichts angeschnitten", s.evaluate("!anim() && [...band().firstElementChild.children].some(x => x.hidden)"))
    s.evaluate("setze(20)"); time.sleep(.2); s.evaluate("e.remove()"); ok("nach dem Entfernen läuft nichts", s.evaluate("document.getAnimations().length === 0"))
    print("Fehler:", [f for f in fehler if "404" not in f])
