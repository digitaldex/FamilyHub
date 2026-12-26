// Editor: Module auf dem Raster anordnen und einstellen.
// Kennt kein Modul beim Namen. Was es gibt und was einstellbar ist, steht im Katalog vom Server.
import { sofort, laden, FELD, BREITE, HOEHE } from "/anzeige/anzeige.js";

const GB = BREITE / FELD, GH = HOEHE / FELD;
const kopie = (x) => JSON.parse(JSON.stringify(x));
const klemme = (v, a, b) => Math.max(a, Math.min(b, v));

// h("button", {class: "x", onclick: f}, "Text", kind, ...)
function h(art, werte = {}, ...kinder) {
  const e = document.createElement(art);
  for (const [k, v] of Object.entries(werte)) {
    if (k.startsWith("on")) e[k] = v;
    else if (v === true) e.setAttribute(k, "");
    else if (v !== false && v != null) e.setAttribute(k, v);
  }
  e.append(...kinder.filter((x) => x != null && x !== false));
  return e;
}
const BILDER = {
  zurueck: "M8 5L3 10l5 5M3 10h11a6 6 0 0 1 0 12h-3", vor: "M16 5l5 5-5 5M21 10H10a6 6 0 0 0 0 12h3",
  auge: "M2 12s4-7 10-7 10 7 10 7-4 7-10 7S2 12 2 12zM12 9a3 3 0 1 0 0 6 3 3 0 0 0 0-6z",
  zu: "M2 12s4-7 10-7 10 7 10 7-4 7-10 7S2 12 2 12zM4 20L20 4",
};
function symbol(name, titel, onclick) {
  const b = h("button", { class: "icon", type: "button", "aria-label": titel, title: titel, onclick });
  b.innerHTML = `<svg viewBox="0 0 24 24" aria-hidden="true"><path d="${BILDER[name]}"/></svg>`;
  return b;
}

export const Editor = {
  mounted() {
    this.S = JSON.parse(this.el.dataset.start);
    this.akt = this.S.layouts[0].id;
    this.sel = null;
    this.raster = false;
    this.verlauf = {};
    this.gesichert = new Map(this.S.layouts.map((l) => [l.id, JSON.stringify(l.module)]));
    this.stand = JSON.stringify(this.L().module);
    this.aufbauen();
    this.tasten = (e) => this.taste(e);
    this.warnung = (e) => { if (this.offen()) e.preventDefault(); };
    addEventListener("keydown", this.tasten);
    addEventListener("beforeunload", this.warnung);
    this.groesse = new ResizeObserver(() => this.passen());
    this.groesse.observe(this.platz);
    this.handleEvent("werte", (w) => { this.S.daten.werte = w; sofort(this.buehne, { ...this.S, module: this.L().module }, "/anzeige/"); });
    this.handleEvent("daten", ({ daten }) => { this.S.daten = daten; this.buehneZeichnen(); });
    laden(this.S, "/anzeige/", this.S.katalog.map((k) => k.schluessel)).then(() => this.alles());
  },
  destroyed() {
    removeEventListener("keydown", this.tasten);
    removeEventListener("beforeunload", this.warnung);
    this.groesse.disconnect();
  },

  L() { return this.S.layouts.find((l) => l.id === this.akt); },
  M() { return this.L().module.find((m) => m.id === this.sel); },
  K(m) { return this.S.katalog.find((k) => k.schluessel === m.modul); },
  offen() { return this.S.layouts.some((l) => JSON.stringify(l.module) !== this.gesichert.get(l.id)); },

  aufbauen() {
    this.wahl = h("select", { "aria-label": "Layout", onchange: (e) => this.wechseln(+e.target.value) },
      ...this.S.layouts.map((l) => h("option", { value: l.id }, l.name)));
    this.bZurueck = symbol("zurueck", "Rückgängig", () => this.schritt("alt", "neu"));
    this.bVor = symbol("vor", "Wiederholen", () => this.schritt("neu", "alt"));
    this.bRaster = h("button", { type: "button", onclick: () => { this.raster = !this.raster; this.rasterZeigen(); } }, "Raster");
    this.bSpeichern = h("button", { type: "button", class: "haupt", onclick: () => this.speichern() }, "Speichern");
    this.meldung = h("span", { class: "leise", role: "status" });
    this.buehne = h("div", { class: "buehne" });
    this.linien = h("div", { class: "raster", hidden: true });
    this.griffe = h("div", { class: "griffe" });
    this.tv = h("div", { class: "tv" }, this.buehne, this.linien, this.griffe);
    this.rahmen = h("div", { class: "tvrahmen" }, this.tv);
    this.platz = h("div", { class: "platz" }, this.rahmen);
    this.rechts = h("aside", { class: "rechts", "aria-label": "Einstellungen" });
    this.el.append(
      h("div", { class: "leiste2" }, this.wahl, this.bZurueck, this.bVor, this.bRaster, h("span", { class: "weit" }), this.meldung, this.bSpeichern),
      this.platz, this.rechts);
    this.platz.onpointerdown = (e) => this.greifen(e);
    this.platz.onpointermove = (e) => this.ziehen(e);
    this.platz.onpointerup = this.platz.onpointercancel = () => this.loslassen();
  },

  passen() {
    if (!this.platz.clientWidth) return;
    const r = innerWidth <= 820 ? 24 : 56;
    this.k = Math.max(0.05, Math.min((this.platz.clientWidth - r) / BREITE, (this.platz.clientHeight - r) / HOEHE));
    this.rahmen.style.width = `${BREITE * this.k}px`;
    this.rahmen.style.height = `${HOEHE * this.k}px`;
    this.tv.style.transform = `scale(${this.k})`;
  },

  alles() { this.buehneZeichnen(); this.seiteZeichnen(); this.knoepfe(); },
  buehneZeichnen() {
    sofort(this.buehne, { ...this.S, module: this.L().module }, "/anzeige/");
    this.griffe.replaceChildren(...this.L().module.map((m) => {
      const g = h("div", { class: "griff" + (m.id === this.sel ? " sel" : ""), "data-id": m.id, tabindex: 0, role: "button", "aria-label": this.K(m).name }, h("i"));
      this.legen(g, m);
      return g;
    }));
  },
  legen(g, m) { g.style.cssText = `left:${m.x * FELD}px;top:${m.y * FELD}px;width:${m.b * FELD}px;height:${m.h * FELD}px`; },
  // nur das gewählte Modul nachziehen, ohne die Griffe neu zu bauen
  nachziehen(m) {
    sofort(this.buehne, { ...this.S, module: this.L().module }, "/anzeige/");
    const g = this.griffe.querySelector(`[data-id="${m.id}"]`);
    if (g) this.legen(g, m);
  },
  rasterZeigen(an = this.raster) { this.linien.hidden = !an; this.bRaster.setAttribute("aria-pressed", this.raster); },
  knoepfe() {
    const v = this.V();
    this.bZurueck.disabled = !v.alt.length;
    this.bVor.disabled = !v.neu.length;
    const o = this.offen();
    this.bSpeichern.disabled = !o;
    this.meldung.textContent = o ? "Nicht gespeichert" : this.gespeichert ? "Gespeichert" : "";
  },

  // ---- Verlauf, je Layout getrennt
  V() { return (this.verlauf[this.akt] ??= { alt: [], neu: [] }); },
  merken() {
    const j = JSON.stringify(this.L().module);
    if (j === this.stand) return;
    const v = this.V();
    v.alt.push(this.stand);
    if (v.alt.length > 60) v.alt.shift();
    v.neu = [];
    this.stand = j;
    this.knoepfe();
  },
  schritt(von, nach) {
    const v = this.V();
    if (!v[von].length) return;
    v[nach].push(this.stand);
    this.stand = v[von].pop();
    this.L().module = JSON.parse(this.stand);
    if (!this.M()) this.sel = null;
    this.alles();
  },
  wechseln(id) {
    this.akt = id;
    this.sel = null;
    this.stand = JSON.stringify(this.L().module);
    this.alles();
  },
  speichern() {
    if (!this.offen()) return;
    const geschickt = this.S.layouts.filter((l) => JSON.stringify(l.module) !== this.gesichert.get(l.id));
    const text = new Map(geschickt.map((l) => [l.id, JSON.stringify(l.module)]));
    this.pushEvent("speichern", { layouts: geschickt.map(({ id, module }) => ({ id, module })) }, ({ layouts }) => {
      for (const neu of layouts) {
        const l = this.S.layouts.find((x) => x.id === neu.id);
        if (!l || !text.has(l.id)) continue;
        // Inzwischen weitergearbeitet? Dann nicht überschreiben
        if (JSON.stringify(l.module) !== text.get(l.id)) { this.gesichert.set(l.id, text.get(l.id)); continue; }
        const platz = l.module.findIndex((m) => m.id === this.sel);
        l.module = neu.module;
        this.gesichert.set(l.id, JSON.stringify(neu.module));
        if (l.id === this.akt) {
          this.stand = JSON.stringify(neu.module);
          this.sel = neu.module[platz]?.id ?? null;
        }
      }
      this.gespeichert = true;
      this.alles();
    });
  },

  // ---- Maus und Finger
  waehlen(id) {
    this.sel = id;
    for (const g of this.griffe.children) g.classList.toggle("sel", g.dataset.id === id);
    this.seiteZeichnen();
    this.rechts.scrollTop = 0;
  },
  greifen(e) {
    const g = e.target.closest(".griff");
    if (!g) { if (this.sel) this.waehlen(null); return; }
    const war = this.sel === g.dataset.id;
    if (!war) this.waehlen(g.dataset.id);
    // Mit dem Finger erst antippen, dann ziehen, sonst verschiebt man beim Blättern
    if (e.pointerType !== "mouse" && !war) return;
    const m = this.M();
    this.zug = { m, groesse: e.target.localName === "i", px: e.clientX, py: e.clientY, x: m.x, y: m.y, b: m.b, h: m.h };
    this.platz.setPointerCapture(e.pointerId);
    this.rasterZeigen(true);
    e.preventDefault();
  },
  ziehen(e) {
    const z = this.zug;
    if (!z) return;
    const dx = Math.round((e.clientX - z.px) / this.k / FELD), dy = Math.round((e.clientY - z.py) / this.k / FELD);
    if (z.groesse) Object.assign(z.m, { b: z.b + dx, h: z.h + dy });
    else Object.assign(z.m, { x: z.x + dx, y: z.y + dy });
    this.begrenzen(z.m, z.groesse);
    this.nachziehen(z.m);
    this.lageZeigen(z.m);
  },
  loslassen() {
    if (!this.zug) return;
    this.zug = null;
    this.rasterZeigen();
    this.merken();
  },
  begrenzen(m, groesse = false) {
    const [mb, mh] = this.K(m).mindest;
    m.b = klemme(Math.round(m.b) || mb, mb, groesse ? GB - m.x : GB);
    m.h = klemme(Math.round(m.h) || mh, mh, groesse ? GH - m.y : GH);
    m.x = klemme(Math.round(m.x) || 0, 0, GB - m.b);
    m.y = klemme(Math.round(m.y) || 0, 0, GH - m.h);
  },
  taste(e) {
    if (/INPUT|SELECT|TEXTAREA/.test(e.target.tagName)) return;
    const k = e.key.toLowerCase();
    if (e.ctrlKey || e.metaKey) {
      if (k === "z" || k === "y") { e.preventDefault(); k === "y" || e.shiftKey ? this.schritt("neu", "alt") : this.schritt("alt", "neu"); }
      if (k === "s") { e.preventDefault(); this.speichern(); }
      return;
    }
    const g = e.target.closest?.(".griff");
    if (g && (k === "enter" || k === " ")) { e.preventDefault(); return this.waehlen(g.dataset.id); }
    const m = this.M();
    if (!m) return;
    const d = { arrowleft: [-1, 0], arrowright: [1, 0], arrowup: [0, -1], arrowdown: [0, 1] }[k];
    if (d) {
      e.preventDefault();
      if (e.shiftKey) { m.b += d[0]; m.h += d[1]; } else { m.x += d[0]; m.y += d[1]; }
      this.begrenzen(m, e.shiftKey);
      this.nachziehen(m);
      this.lageZeigen(m);
      this.merken();
    } else if (k === "delete" || k === "backspace") { e.preventDefault(); this.loeschen(); }
    else if (k === "escape") this.waehlen(null);
  },

  // ---- Module anlegen, kopieren, löschen
  neueId() { return "n" + Date.now() + Math.random().toString(36).slice(2, 6); },
  hinzufuegen(k) {
    const [b, h] = k.groesse, liste = this.L().module;
    const m = { id: this.neueId(), modul: k.schluessel, x: 0, y: 0, b, h, zu: false, einstellungen: kopie(k.standard), stil: kopie(this.S.stil) };
    const frei = (x, y) => !liste.some((o) => x < o.x + o.b && o.x < x + b && y < o.y + o.h && o.y < y + h);
    suche: for (let y = 0; y <= GH - h; y++) for (let x = 0; x <= GB - b; x++) if (frei(x, y)) { m.x = x; m.y = y; break suche; }
    this.dazu(m);
  },
  dazu(m) {
    this.L().module.push(m);
    this.sel = m.id;
    this.alles();
    this.rechts.scrollTop = 0;
    this.merken();
  },
  verdoppeln() {
    const m = kopie(this.M());
    Object.assign(m, { id: this.neueId(), x: m.x + 1, y: m.y + 1 });
    this.begrenzen(m);
    this.dazu(m);
  },
  loeschen() {
    this.L().module = this.L().module.filter((m) => m.id !== this.sel);
    this.sel = null;
    this.alles();
    this.merken();
  },

  // ---- Seitenleiste
  seiteZeichnen() { this.rechts.replaceChildren(...(this.M() ? this.formular(this.M()) : this.uebersicht())); },
  uebersicht() {
    const liste = this.L().module.map((m) => h("div", { class: "ml" },
      h("button", { type: "button", onclick: () => this.waehlen(m.id) }, this.K(m).name, m.einstellungen.ansicht ? ` · ${m.einstellungen.ansicht}` : ""),
      symbol(m.zu ? "zu" : "auge", m.zu ? "Einblenden" : "Ausblenden", () => { m.zu = !m.zu; this.alles(); this.merken(); })));
    return [
      h("div", {}, h("h2", {}, "Module"), h("p", { class: "leise" }, "Modul anklicken, dann ziehen. Am roten Punkt änderst du die Größe.")),
      h("div", { class: "stapel" }, ...(liste.length ? liste : [h("p", {}, "Noch leer. Füge unten das erste Modul hinzu.")])),
      h("div", { class: "gr" }, h("h3", {}, "Hinzufügen"), h("div", { class: "auswahl" },
        ...this.S.katalog.map((k) => h("button", { type: "button", onclick: () => this.hinzufuegen(k) }, k.name, h("small", {}, k.beschreibung))))),
    ];
  },
  formular(m) {
    const k = this.K(m), e = m.einstellungen, s = m.stil;
    const setzen = (ziel, name) => (wert) => { ziel[name] = wert; this.nachziehen(m); };
    const felder = k.felder
      .filter((f) => Object.entries(f.wenn || {}).every(([n, w]) => e[n] === w))
      .map((f) => this.feld(f, e[f.name], setzen(e, f.name), k.felder.some((x) => x.wenn && f.name in x.wenn)));
    return [
      h("div", { class: "reihe" }, h("h2", { class: "weit" }, k.name), h("button", { type: "button", onclick: () => this.waehlen(null) }, "Fertig")),
      ...felder,
      h("div", { class: "gr" }, h("h3", {}, "Aussehen"),
        this.feld({ titel: "Schriftgröße", typ: "zahl", min: 50, max: 400, schritt: 5, einheit: " %" }, s.groesse, setzen(s, "groesse")),
        this.feld({ titel: "Textfarbe", typ: "farbe" }, s.farbe, setzen(s, "farbe")),
        this.feld({ titel: "Hintergrundfläche", typ: "farbe" }, s.flaeche, setzen(s, "flaeche")),
        this.feld({ titel: "Deckkraft der Fläche", typ: "zahl", min: 0, max: 90, schritt: 5, einheit: " %" }, s.deckkraft, setzen(s, "deckkraft")),
        this.feld({ titel: "Ausrichtung", typ: "auswahl", werte: ["left", "center", "right"], namen: ["Links", "Mitte", "Rechts"] }, s.ausrichtung, setzen(s, "ausrichtung"))),
      h("div", { class: "gr" }, h("h3", {}, `Position im Raster (${GB} × ${GH})`),
        h("div", { class: "vier" }, ...[["x", "Links"], ["y", "Oben"], ["b", "Breite"], ["h", "Höhe"]].map(([n, t]) =>
          h("label", {}, t, h("input", { type: "number", "data-lage": n, value: m[n],
            onchange: (ev) => { m[n] = +ev.target.value; this.begrenzen(m); this.nachziehen(m); this.lageZeigen(m); this.merken(); } })))),
        h("div", { class: "reihe" },
          h("button", { type: "button", onclick: () => this.verdoppeln() }, "Duplizieren"),
          h("button", { type: "button", onclick: () => { const l = this.L(); l.module = l.module.filter((x) => x !== m).concat(m); this.buehneZeichnen(); this.merken(); } }, "Nach vorn"),
          h("button", { type: "button", onclick: () => this.loeschen() }, "Löschen"))),
    ];
  },
  lageZeigen(m) { for (const i of this.rechts.querySelectorAll("[data-lage]")) i.value = m[i.dataset.lage]; },

  // Ein Eingabefeld nach Typ. "steuert": andere Felder hängen davon ab, danach neu aufbauen
  feld(f, wert, setzen, steuert) {
    const fertig = () => { this.merken(); if (steuert) this.seiteZeichnen(); };
    const nimm = (w) => { setzen(w); };
    switch (f.typ) {
      case "ja_nein":
        return h("label", { class: "q" }, f.titel, h("input", { type: "checkbox", class: "schalter", checked: wert, onchange: (e) => { nimm(e.target.checked); fertig(); } }));
      case "zahl": {
        const zeige = h("b", {}, wert + (f.einheit || ""));
        return h("label", {}, h("span", {}, f.titel + ": ", zeige), h("input", { type: "range", min: f.min, max: f.max, step: f.schritt || 1, value: wert,
          oninput: (e) => { zeige.textContent = e.target.value + (f.einheit || ""); nimm(+e.target.value); }, onchange: fertig }));
      }
      case "auswahl":
        return h("label", {}, f.titel, h("select", { onchange: (e) => { nimm(e.target.value); fertig(); } },
          ...f.werte.map((w, i) => h("option", { value: w, selected: w === wert }, f.namen?.[i] ?? w))));
      case "farbe":
        return h("label", { class: "q" }, f.titel, h("input", { type: "color", value: wert, oninput: (e) => nimm(e.target.value), onchange: fertig }));
      case "text":
        return h("label", {}, f.titel, h("input", { type: "text", maxlength: f.max, value: wert, oninput: (e) => nimm(e.target.value), onchange: fertig }));
      case "absatz": {
        const t = h("textarea", { rows: 4, maxlength: f.max, oninput: (e) => nimm(e.target.value), onchange: fertig });
        t.value = wert;
        return h("label", {}, f.titel, t);
      }
      case "messwert":
        return h("label", {}, f.titel, h("select", { onchange: (e) => { nimm(e.target.value ? +e.target.value : null); fertig(); } },
          h("option", { value: "", selected: wert == null }, f.leer || "–"),
          ...this.S.werteliste.map((x) => h("option", { value: x.id, selected: x.id === wert }, x.name))));
      case "messwerte":
      case "zustaende":
      case "kalender": {
        const quelle = { kalender: this.S.kalender, messwerte: this.S.werteliste, zustaende: this.S.zustandliste }[f.typ];
        const alle = quelle.map((x) => x.id);
        return h("div", { class: "stapel" }, f.titel, ...(alle.length ? quelle.map((x) => h("label", { class: "q" },
          h("span", {}, x.farbe && h("span", { style: `color:${x.farbe}` }, "● "), x.name),
          h("input", { type: "checkbox", class: "schalter", checked: !wert || wert.includes(x.id), onchange: (e) => {
            const an = new Set(wert || alle);
            e.target.checked ? an.add(x.id) : an.delete(x.id);
            wert = alle.every((i) => an.has(i)) ? null : [...an];
            nimm(wert);
            fertig();
          } }))) : [h("small", {}, f.typ === "kalender" ? "Noch kein Kalender angelegt, siehe Quellen." : `Noch keine ${f.typ === "zustaende" ? "Zustände" : "Werte"} angelegt, siehe Quellen, Home Assistant.`)]));
      }
    }
    return h("p", {}, `Unbekannter Feldtyp ${f.typ}`);
  },
};
