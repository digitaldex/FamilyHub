# Eigener Größenregler für Termine: Nur die Termine ändern sich, und es passen entsprechend mehr hinein.
# Dazu ein Tag mit zu vielen Terminen in der ersten Woche: "+N" statt abgeschnittener Zeilen.
with sync_playwright() as p:
    c, a = angemeldet(p)
    s = neue_seite(c, 700, 1300)
    s.goto(S + "/bilder"); s.set_content("<body style='background:#234;color:#fff;font-family:sans-serif'><div id=k style='width:600px;font-size:28px'></div>")
    s.add_script_tag(url="/anzeige/kd-kalender.js", type="module"); s.wait_for_function("!!customElements.get('kd-kalender')")
    s.evaluate("""() => { const t = new Date().toLocaleDateString('sv');
      window.zeige = (ansicht, g, h) => { k.style.height = h + 'px'; let e = k.firstElementChild; if (!e) { e = document.createElement('kd-kalender'); k.append(e); }
        e.zustand = {einstellungen: {ansicht, tage: 14, wochen: 4, ort: true, kw: true, termingroesse: g, kalender: null}, sprache: 'de', zeitzone: 'Europe/Berlin',
          daten: {kalender: [{id: 1, name: 'F', farbe: '#4d97d1'}], termine: Array.from({length: 12}, (_, i) => ({titel: 'Termin ' + i, ort: '', ganztag: true, start: t, ende: t, kal: 1, symbol: null}))}}; };
      window.wurzel = () => k.firstElementChild.shadowRoot;
      window.mass = (w) => parseFloat(getComputedStyle(wurzel().querySelector(w)).fontSize);
      window.sichtbar = (w) => [...wurzel().querySelectorAll(w)].filter(e => e.offsetHeight).length; }""")
    for ansicht, termin, kopf, h in (("Liste", ".t", ".tag h4", 400), ("Woche", ".b", ".we h4", 200), ("Monat", ".b:not(.mehr)", ".z>b", 900)):
        e = []
        for g in (100, 60, 100):
            s.evaluate("([a, g, h]) => zeige(a, g, h)", [ansicht, g, h]); time.sleep(.3)
            e.append((round(s.evaluate(f"mass('{termin}')"), 2), s.evaluate(f"mass('{kopf}')"), s.evaluate(f"sichtbar('{termin}')")))
        ok(f"{ansicht}: Schrift {e[0][0]} -> {e[1][0]}, sichtbar {e[0][2]} -> {e[1][2]}, Kopf bleibt", abs(e[1][0] / e[0][0] - .6) < .01 and e[1][1] == e[0][1] and e[1][2] > e[0][2] and e[2] == e[0])
    r = s.evaluate("() => { const h = wurzel().querySelector('.heute'), m = h.querySelector('.mehr'); return [m.textContent, sichtbar('.heute .b:not(.mehr)'), m.getBoundingClientRect().bottom <= h.parentElement.getBoundingClientRect().bottom + 1] }")
    ok(f"voller Tag in der ersten Woche: {r[1]} sichtbar und {r[0]}, nichts abgeschnitten", r[0] == f"+{12 - r[1]}" and r[2])
