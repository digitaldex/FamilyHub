// <kd-kalender>: Termine als Liste, Woche oder Monat.
// Bekommt über die Eigenschaft "zustand":
// {einstellungen: {ansicht, tage, wochen, ort, kw, termingroesse, kalender}, daten: {kalender, termine}, sprache, zeitzone}
// Termine tragen Ortszeit als Text ("2026-12-22" ganztägig, ende exklusiv; sonst "2026-12-22T17:00").
// Es wird nie in Zeitzonen umgerechnet: nur Textvergleich und Rechnung mit Tageszahlen.
const NS_KAL = "http://www.w3.org/2000/svg";
const SYM = {
  Tonne: '<path d="M4 7h16M9 7V4h6v3M6 7l1 14h10l1-14"/>',
  Torte: '<path d="M4 21v-9h16v9zM4 16h16M12 12V7M12 4v.01"/>',
  Schule: '<path d="M2 9l10-5 10 5-10 5zM6 11v6c3 3 9 3 12 0v-6"/>',
  Sport: '<circle cx="12" cy="12" r="9"/><path d="M3 12h18M12 3c5 5 5 13 0 18"/>',
  Arzt: '<path d="M9 3h6v6h6v6h-6v6H9v-6H3V9h6z"/>',
  Koffer: '<path d="M3 8h18v12H3zM9 8V4h6v4"/>',
};
const TAG = 864e5;
const FARBE = /^#[0-9a-fA-F]{3,8}$/;
const GRAU = "#888888";
const ANSICHTEN = ["Liste", "Woche", "Monat"];

// "2026-12-22..." -> Tageszahl seit 1970 (oder null)
const tagNr = (t) => {
  const m = /^(\d{4})-(\d{2})-(\d{2})/.exec(typeof t === "string" ? t : "");
  return m ? Math.floor(Date.UTC(+m[1], +m[2] - 1, +m[3]) / TAG) : null;
};
const zeitTeil = (t) => {
  const m = /^\d{4}-\d{2}-\d{2}T(\d{2}:\d{2})/.exec(typeof t === "string" ? t : "");
  return m ? m[1] : "";
};
const zahl = (v, min, max, std) => (Number.isInteger(v) ? Math.min(max, Math.max(min, v)) : std);
const ja = (v, std) => (typeof v === "boolean" ? v : std);
const datum = (n) => new Date(n * TAG);
const zwei = (n) => String(n).padStart(2, "0");
const kwVon = (n) => {
  const t = datum(n);
  t.setUTCDate(t.getUTCDate() + 4 - (t.getUTCDay() || 7));
  return Math.ceil(((t - Date.UTC(t.getUTCFullYear(), 0, 1)) / TAG + 1) / 7);
};
const el = (art, klasse, text) => {
  const e = document.createElement(art);
  if (klasse) e.className = klasse;
  if (text !== undefined && text !== null) e.textContent = text;
  return e;
};
const symbol = (name) => {
  const s = document.createElementNS(NS_KAL, "svg");
  s.setAttribute("viewBox", "0 0 24 24");
  s.setAttribute("class", "sy");
  s.innerHTML = SYM[name];
  return s;
};
const hatSymbol = (n) => typeof n === "string" && Object.prototype.hasOwnProperty.call(SYM, n);

class KdKalender extends HTMLElement {
  #z = {};
  #f = null;
  #takt = null;
  #beob = null;
  #sig = null;
  #ansicht = "";
  #versteckt = [];
  #wurzel = null;

  constructor() {
    super();
    this.attachShadow({ mode: "open" }).innerHTML = `<style>
      :host{display:block;height:100%}
      .w{height:100%;overflow:hidden;text-align:left}
      [hidden]{display:none!important}
      .h{font-size:.7em;opacity:.7}
      .tag{margin-bottom:.9em}
      .tag h4{margin:0 0 .25em;font-weight:400;font-size:.82em;border-bottom:1px solid rgb(255 255 255/.4);padding-bottom:.15em}
      .tag h4 b{font-weight:300;font-size:1.6em;margin-right:.25em}
      .t{display:grid;grid-template-columns:4.9em minmax(0,1fr);font-size:calc(.78em*var(--t,1));border-left:.22em solid;padding:.18em 0 .18em .45em;margin-top:.25em}
      .t b{font-weight:500}
      .t small{grid-column:2;color:inherit;font-size:.82em;opacity:.8}
      .sy{width:1em;height:1em;vertical-align:-.13em;margin-right:.3em;fill:none;stroke:currentColor;stroke-width:2;stroke-linejoin:round;stroke-linecap:round}
      .mon{height:100%;display:grid;grid-template-rows:auto;grid-auto-rows:minmax(0,1fr)}
      .wo{display:grid;grid-template-columns:1.2em repeat(7,minmax(0,1fr));overflow:hidden}
      .mon.ok .wo{grid-template-columns:0 repeat(7,minmax(0,1fr))}
      .mon.ok .kw{visibility:hidden}
      .kw{font-size:.55em;opacity:.7;padding-top:.9em}
      .z{text-align:center;padding:0 .08em;min-width:0}
      .z>b{display:inline-block;font-weight:300;font-size:1.4em;line-height:1.35em;min-width:1.35em}
      .z.heute>b{background:#d11a1a;border-radius:50%;font-weight:400}
      .z.alt{opacity:.5}
      .b{font-size:calc(.56em*var(--t,1));line-height:1.5;text-align:left;white-space:nowrap;overflow:hidden;text-overflow:ellipsis;border-radius:.2em;padding:0 .3em;margin-top:.12em}
      .b .sy{width:1em;height:1em}
      .b.mehr{opacity:.8;background:none}
      .we{height:100%;display:grid;grid-template-columns:repeat(var(--n),minmax(0,1fr));gap:.3em}
      .we>div{border-top:1px solid rgb(255 255 255/.4);padding-top:.2em;overflow:hidden;min-width:0}
      .we h4{margin:0 0 .3em;font-weight:400;font-size:.8em}
    </style><div class="w"></div>`;
    this.#wurzel = this.shadowRoot.querySelector(".w");
  }

  set zustand(z) {
    this.#z = z && typeof z === "object" ? z : {};
    try {
      this.#formate();
    } catch (f) {
      console.error("kd-kalender", f);
    }
    this.#zeichnen();
  }

  connectedCallback() {
    if (typeof ResizeObserver === "function") {
      this.#beob = new ResizeObserver(() => this.#passen());
      this.#beob.observe(this);
    }
    this.#minute();
  }

  disconnectedCallback() {
    clearTimeout(this.#takt);
    if (this.#beob) this.#beob.disconnect();
    this.#beob = null;
  }

  // einmal je Minute prüfen; neu gezeichnet wird nur, wenn sich der Inhalt ändert
  #minute = () => {
    clearTimeout(this.#takt);
    this.#zeichnen();
    this.#takt = setTimeout(this.#minute, 60000 - (Date.now() % 60000) + 50);
  };

  #formate() {
    const l = this.#z.sprache === "en" ? "en-GB" : "de-DE";
    const mk = (o) => new Intl.DateTimeFormat(l, { timeZone: "UTC", ...o });
    const o = { year: "numeric", month: "2-digit", day: "2-digit", hour: "2-digit", minute: "2-digit", hourCycle: "h23" };
    let jetzt;
    try {
      jetzt = new Intl.DateTimeFormat("en-CA", { ...o, timeZone: this.#z.zeitzone });
    } catch {
      jetzt = new Intl.DateTimeFormat("en-CA", o);
    }
    this.#f = {
      wt: mk({ weekday: "long" }), wk: mk({ weekday: "short" }),
      mon: mk({ month: "long" }), monK: mk({ month: "short" }), jetzt,
    };
  }

  // heutiger Tag und Uhrzeit in der Zeitzone des Geräts
  #jetzt() {
    const t = Object.fromEntries(this.#f.jetzt.formatToParts(new Date()).map((p) => [p.type, p.value]));
    return { heute: Math.floor(Date.UTC(+t.year, +t.month - 1, +t.day) / TAG), zeit: `${t.hour}:${t.minute}` };
  }

  // gültige Termine mit Tageszahlen, nach den Einstellungen gefiltert
  #termine(d, e) {
    const farben = new Map();
    for (const k of Array.isArray(d.kalender) ? d.kalender : []) {
      if (k && typeof k === "object") farben.set(k.id, FARBE.test(k.farbe) ? k.farbe : GRAU);
    }
    const erlaubt = Array.isArray(e.kalender) ? new Set(e.kalender) : null;
    const aus = [];
    for (const t of Array.isArray(d.termine) ? d.termine : []) {
      if (!t || typeof t !== "object" || (erlaubt && !erlaubt.has(t.kal))) continue;
      const von = tagNr(t.start);
      if (von === null) continue;
      const ganz = t.ganztag === true;
      let bis = tagNr(t.ende);
      let ez = ganz ? "" : zeitTeil(t.ende);
      if (bis === null || bis < von) {
        bis = von;
        ez = "";
      } else if (ganz) {
        bis = Math.max(von, bis - 1); // Ende ist exklusiv
      } else if (ez === "00:00" && bis > von) {
        bis -= 1; // endet um Mitternacht: gehört nicht zum Folgetag
        ez = "24:00";
      }
      aus.push({
        von, bis, ganz, vz: ganz ? "" : zeitTeil(t.start), ez,
        titel: typeof t.titel === "string" ? t.titel : "",
        ort: typeof t.ort === "string" ? t.ort : "",
        farbe: farben.get(t.kal) ?? GRAU,
        symbol: hatSymbol(t.symbol) ? t.symbol : null,
      });
    }
    return aus;
  }

  // Modell der Darstellung: reiner Text und Zahlen, daran erkennt man Änderungen
  #bauen() {
    const en = this.#z.sprache === "en";
    const e = this.#z.einstellungen && typeof this.#z.einstellungen === "object" ? this.#z.einstellungen : {};
    const d = this.#z.daten && typeof this.#z.daten === "object" ? this.#z.daten : null;
    if (!d) return { a: "hinweis", text: en ? "No calendar set up yet" : "Noch kein Kalender eingerichtet" };
    const { heute, zeit } = this.#jetzt();
    const termine = this.#termine(d, e);
    const a = ANSICHTEN.includes(e.ansicht) ? e.ansicht : "Liste";
    const mitOrt = ja(e.ort, true);

    const eintraege = (n, liste) =>
      termine
        .filter((t) => t.von <= n && n <= t.bis)
        // in der Liste sind heute beendete Termine weg
        .filter((t) => !(liste && n === heute && !t.ganz && t.bis === heute && t.ez && t.ez <= zeit))
        .map((t) => {
          const g = t.ganz || n > t.von; // Folgetage ohne Uhrzeit
          const i = { g, z: g ? "" : t.vz, t: t.titel, f: t.farbe, s: t.symbol };
          if (liste && mitOrt && t.ort) i.o = t.ort;
          return i;
        })
        .sort((x, y) => (x.g === y.g ? (x.z < y.z ? -1 : x.z > y.z ? 1 : 0) : x.g ? -1 : 1));

    if (a === "Liste") {
      const anzahl = zahl(e.tage, 1, 30, 14);
      const tage = [];
      const mh = datum(heute).getUTCMonth();
      for (let i = 0; i < anzahl; i++) {
        const items = eintraege(heute + i, true);
        if (!items.length) continue;
        const dt = datum(heute + i);
        const rel = i === 0 ? (en ? "today" : "heute") : i === 1 ? (en ? "tomorrow" : "morgen") : "";
        tage.push({
          nr: zwei(dt.getUTCDate()),
          kopf: (dt.getUTCMonth() !== mh ? this.#f.mon.format(dt) + ", " : "") + this.#f.wt.format(dt) + (rel ? " · " + rel : ""),
          items,
        });
      }
      return { a, tage, leer: en ? "No events" : "Keine Termine", ganz: en ? "All day" : "Ganztägig" };
    }
    if (a === "Woche") {
      const spalten = [];
      for (let i = 0; i < 7; i++) {
        const dt = datum(heute + i);
        const name = i === 0 ? (en ? "Today" : "Heute") : this.#f.wk.format(dt).replace(".", "").slice(0, 2);
        spalten.push({ kopf: `${name} ${dt.getUTCDate()}.`, items: eintraege(heute + i, false) });
      }
      return { a, spalten };
    }
    const start = heute - ((datum(heute).getUTCDay() + 6) % 7);
    const wochen = [];
    for (let w = 0; w < zahl(e.wochen, 2, 6, 5); w++) {
      const tage = [];
      for (let i = 0; i < 7; i++) {
        const n = start + w * 7 + i, dt = datum(n);
        const monat = n !== heute && (dt.getUTCDate() === 1 || (w === 0 && i === 0));
        tage.push({
          z: monat ? this.#f.monK.format(dt).replace(".", "").slice(0, 3) : String(dt.getUTCDate()),
          k: n === heute ? "heute" : n < heute ? "alt" : "",
          items: eintraege(n, false),
        });
      }
      wochen.push({ kw: kwVon(start + w * 7), tage });
    }
    return {
      a, kw: ja(e.kw, true), wochen,
      wt: [0, 1, 2, 3, 4, 5, 6].map((i) => this.#f.wk.format(datum(start + i)).replace(".", "").slice(0, 2)),
    };
  }

  #zeichnen() {
    if (!this.#f) return;
    let m;
    try {
      m = this.#bauen();
    } catch (f) {
      console.error("kd-kalender", f);
      m = { a: "fehler" };
    }
    // eigene Schriftgröße nur für die Termine; ändert auch, wie viele hineinpassen
    m.gr = zahl(this.#z.einstellungen?.termingroesse, 50, 150, 90) / 100;
    const sig = JSON.stringify(m);
    if (sig === this.#sig) return;
    this.#sig = sig;
    this.#ansicht = m.a;
    const w = this.#wurzel;
    w.replaceChildren();
    w.style.setProperty("--t", String(m.gr));
    this.#versteckt = [];
    try {
      if (m.a === "hinweis") w.append(el("div", "h", m.text));
      else if (m.a === "Liste") this.#liste(w, m);
      else if (m.a === "Woche") this.#woche(w, m);
      else if (m.a === "Monat") this.#monat(w, m);
    } catch (f) {
      console.error("kd-kalender", f);
      w.replaceChildren();
    }
    if (this.isConnected) this.#passen();
  }

  #balken(i) {
    const b = el("div", "b");
    if (i.g) b.style.background = `linear-gradient(rgb(0 0 0/.25),rgb(0 0 0/.25)),${i.f}`;
    else {
      b.style.borderLeft = `.25em solid ${i.f}`;
      b.style.background = "rgb(0 0 0/.3)";
    }
    if (i.z) b.append(i.z + " ");
    if (i.s) b.append(symbol(i.s));
    b.append(i.t);
    return b;
  }

  #liste(w, m) {
    const box = el("div", "liste");
    for (const t of m.tage) {
      const tag = el("div", "tag");
      const h = el("h4");
      h.append(el("b", null, t.nr), t.kopf);
      tag.append(h);
      for (const i of t.items) {
        const r = el("div", "t");
        r.style.borderLeftColor = i.f;
        const b = el("b");
        if (i.s) b.append(symbol(i.s));
        b.append(i.t);
        r.append(el("span", null, i.z || m.ganz), b);
        if (i.o) r.append(el("small", null, i.o));
        tag.append(r);
      }
      box.append(tag);
    }
    if (!m.tage.length) box.append(m.leer);
    w.append(box);
  }

  #woche(w, m) {
    const box = el("div", "we");
    box.style.setProperty("--n", "7");
    for (const s of m.spalten) {
      const sp = el("div");
      sp.append(el("h4", null, s.kopf));
      for (const i of s.items) sp.append(this.#balken(i));
      box.append(sp);
    }
    w.append(box);
  }

  #monat(w, m) {
    const box = el("div", "mon" + (m.kw ? "" : " ok"));
    const kopf = el("div", "wo");
    kopf.append(el("span"));
    for (const n of m.wt) {
      const z = el("div", "z", n);
      z.style.fontSize = ".8em";
      kopf.append(z);
    }
    box.append(kopf);
    for (const wo of m.wochen) {
      const zeile = el("div", "wo");
      zeile.append(el("span", "kw", String(wo.kw)));
      for (const t of wo.tage) {
        const z = el("div", "z zelle" + (t.k ? " " + t.k : ""));
        z.append(el("b", null, t.z));
        for (const i of t.items) z.append(this.#balken(i));
        const mehr = el("div", "b mehr");
        mehr.hidden = true;
        z.append(mehr);
        zeile.append(z);
      }
      box.append(zeile);
    }
    w.append(box);
  }

  // Was nicht ganz hineinpasst, wird ausgeblendet. Erst alles messen, dann ändern: ein einziges Layout.
  #passen() {
    const w = this.#wurzel;
    for (const e of this.#versteckt) e.hidden = false;
    this.#versteckt = [];
    for (const e of w.querySelectorAll(".mehr")) e.hidden = true;
    const rahmen = w.getBoundingClientRect();
    if (!(rahmen.height > 0)) return;
    const aus = [], mehr = [];
    const a = this.#ansicht;
    if (a === "Liste") {
      const grenze = rahmen.bottom + 1;
      for (const tag of w.querySelectorAll(".tag")) {
        if (tag.firstElementChild.getBoundingClientRect().bottom > grenze) {
          aus.push(tag);
          continue;
        }
        for (const r of tag.querySelectorAll(".t")) if (r.getBoundingClientRect().bottom > grenze) aus.push(r);
      }
    } else if (a === "Woche") {
      for (const sp of w.querySelectorAll(".we > div")) {
        const grenze = sp.getBoundingClientRect().bottom + 1;
        for (const b of sp.querySelectorAll(".b")) if (b.getBoundingClientRect().bottom > grenze) aus.push(b);
      }
    } else if (a === "Monat") {
      const zellen = w.querySelectorAll(".zelle");
      const probe = w.querySelector(".zelle .b:not(.mehr)");
      if (zellen.length && probe) {
        // Höhe der Woche messen, nicht der Zelle: Die wächst mit ihren Terminen über die Woche hinaus
        const hz = zellen[0].parentElement.clientHeight, hn = zellen[0].firstElementChild.getBoundingClientRect().height;
        const hb = probe.getBoundingClientRect().height + (parseFloat(getComputedStyle(probe).marginTop) || 0);
        const platz = hb > 0 ? Math.floor((hz - hn + 0.5) / hb) : 0;
        for (const z of zellen) {
          const balken = z.querySelectorAll(".b:not(.mehr)");
          if (balken.length <= platz) continue;
          const k = Math.max(platz - 1, 0); // eine Zeile bleibt für "+N"
          for (let i = k; i < balken.length; i++) aus.push(balken[i]);
          mehr.push([z.querySelector(".mehr"), balken.length - k]);
        }
      }
    }
    for (const e of aus) {
      e.hidden = true;
      this.#versteckt.push(e);
    }
    for (const [e, n] of mehr) {
      e.textContent = "+" + n;
      e.hidden = false;
    }
    if (a === "Liste") {
      // Tage ohne sichtbaren Termin verschwinden ganz
      for (const tag of w.querySelectorAll(".tag")) {
        if (!tag.hidden && [...tag.querySelectorAll(".t")].every((r) => r.hidden)) {
          tag.hidden = true;
          this.#versteckt.push(tag);
        }
      }
    }
  }
}
customElements.get("kd-kalender") || customElements.define("kd-kalender", KdKalender);
