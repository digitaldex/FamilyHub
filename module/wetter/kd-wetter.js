// <kd-wetter>: aktuelles Wetter und Vorhersage.
// Bekommt über die Eigenschaft "zustand":
// {einstellungen: {jetzt, gefuehlt, ort, tage, regen}, daten: {ort, jetzt: {grad, gefuehlt, bild}, tage: [{datum, max, min, regen, bild}]}, sprache, zeitzone}
const NS_WETTER = "http://www.w3.org/2000/svg";
const WOLKE = '<path class="v" d="M7 13.500a3.700 3.700 0 0 1-.3-7.400A5 5 0 0 1 16.500 5.600a4 4 0 0 1 .1 7.900z"/>';
const BILD = {
  sonne: '<circle cx="12" cy="12" r="4"/><path d="M12 2.500v2.500M12 19v2.500M2.500 12H5M19 12h2.500M5.300 5.300L7 7M17 17l1.700 1.700M5.300 18.700L7 17M17 7l1.700-1.700"/>',
  mond: '<path d="M20 14.500A8 8 0 1 1 9.500 4a6.500 6.500 0 0 0 10.500 10.500z"/>',
  halb: '<path d="M9 3v1.500M3.500 9H5M5 5l1 1M13 5l-1 1M5.600 11A4 4 0 1 1 12.500 7.500"/><path class="v" d="M9 19.500a3.500 3.500 0 0 1-.2-7 4.700 4.700 0 0 1 9-.5 3.800 3.800 0 0 1 0 7.500z"/>',
  wolken: "",
  regen: WOLKE + '<path d="M8 16.500L7 20M12 16.500L11 20M16 16.500L15 20"/>',
  schnee: WOLKE + '<path d="M8 17.500h.01M12 17.500h.01M16 17.500h.01M10 20.500h.01M14 20.500h.01" stroke-width="2.600"/>',
  nebel: '<path d="M4 7h16M3 11h18M5 15h14M8 19h8"/>',
  gewitter: WOLKE + '<path d="M12.500 14.500l-3 4h4l-2 3.500"/>',
};
// die Wolke allein sitzt tiefer im Bild als beim Regen: eigener Pfad
BILD.wolken = '<path class="v" d="M7 17.500a3.700 3.700 0 0 1-.3-7.400A5 5 0 0 1 16.500 9.600a4 4 0 0 1 .1 7.900z"/>';

const symbol = (name) => {
  const s = document.createElementNS(NS_WETTER, "svg");
  s.setAttribute("viewBox", "0 0 24 24");
  s.setAttribute("class", "wx");
  s.innerHTML = Object.prototype.hasOwnProperty.call(BILD, name) ? BILD[name] : BILD.wolken;
  return s;
};
const grad = (v) => (typeof v === "number" && Number.isFinite(v) ? `${Math.round(v)}°` : "–");
const el = (art, klasse, text) => {
  const e = document.createElement(art);
  if (klasse) e.className = klasse;
  if (text !== undefined) e.textContent = text;
  return e;
};

class KdWetter extends HTMLElement {
  #z = {};
  #takt = null;
  #heute = "";
  #gemessen = null;
  #wurzel = null;

  constructor() {
    super();
    this.attachShadow({ mode: "open" }).innerHTML = `<style>
      :host{display:block;height:100%}
      .w{height:100%;overflow:hidden}
      .o{font-size:.8em;opacity:.85;margin-bottom:.3em}
      .wj{display:flex;align-items:center;gap:.3em;font-size:2.7em;font-weight:300;line-height:1}
      .wj svg{width:1em;height:1em}
      .vt{display:grid;grid-template-columns:repeat(var(--n),minmax(0,1fr));text-align:center;margin-top:1em;gap:.2em}
      .vt.o0{margin-top:0}
      .vt svg{display:block;width:1.9em;height:1.9em;margin:.25em auto}
      .vt small{display:block;color:inherit;font-size:.7em}
      .vt i{font-style:normal;opacity:.7;display:block}
      .wx{fill:none;stroke:currentColor;stroke-width:1.7;stroke-linecap:round;stroke-linejoin:round}
      .wx .v{fill:currentColor}
      .h{font-size:.7em;opacity:.7}
    </style><div class="w"></div>`;
    this.#wurzel = this.shadowRoot.querySelector(".w");
  }

  set zustand(z) {
    this.#z = z && typeof z === "object" ? z : {};
    this.#zeichnen();
  }

  connectedCallback() {
    this.#minute();
  }

  disconnectedCallback() {
    clearTimeout(this.#takt);
  }

  // eigener Fühler statt Wetterdienst; veraltet (5 Minuten) oder ohne Wert gilt wieder der Dienst
  #messwert() {
    const n = this.#z.einstellungen?.fuehler, w = this.#z.werte;
    if (!Number.isInteger(n) || !Array.isArray(w?.werte) || !(Date.now() - Date.parse(w.zeit) < 300000)) return null;
    const x = w.werte.find((v) => v?.id === n)?.wert;
    return Number.isFinite(x) ? x : null;
  }

  // einmal je Minute: nur bei Tageswechsel oder veraltetem Fühler neu zeichnen
  #minute = () => {
    clearTimeout(this.#takt);
    try {
      if (this.#heuteText() !== this.#heute || this.#messwert() !== this.#gemessen) this.#zeichnen();
    } catch (f) {
      console.error("kd-wetter", f);
    }
    this.#takt = setTimeout(this.#minute, 60000 - (Date.now() % 60000) + 50);
  };

  #heuteText() {
    const o = { year: "numeric", month: "2-digit", day: "2-digit" };
    let f;
    try {
      f = new Intl.DateTimeFormat("en-CA", { ...o, timeZone: this.#z.zeitzone });
    } catch {
      f = new Intl.DateTimeFormat("en-CA", o);
    }
    const t = Object.fromEntries(f.formatToParts(new Date()).map((p) => [p.type, p.value]));
    return `${t.year}-${t.month}-${t.day}`;
  }

  #zeichnen() {
    const w = this.#wurzel;
    w.replaceChildren();
    try {
      this.#bauen(w);
    } catch (f) {
      console.error("kd-wetter", f);
      w.replaceChildren();
    }
  }

  #bauen(w) {
    const en = this.#z.sprache === "en";
    const e = this.#z.einstellungen && typeof this.#z.einstellungen === "object" ? this.#z.einstellungen : {};
    const d = this.#z.daten && typeof this.#z.daten === "object" ? this.#z.daten : null;
    this.#heute = this.#heuteText();
    this.#gemessen = this.#messwert();
    if (!d) {
      w.append(el("div", "h", en ? "No weather source set up yet" : "Noch keine Wetterquelle eingerichtet"));
      return;
    }
    if (e.ort === true && typeof d.ort === "string" && d.ort) w.append(el("div", "o", d.ort));
    const j = d.jetzt && typeof d.jetzt === "object" ? d.jetzt : null;
    const mitJetzt = e.jetzt !== false && j, mitGef = e.gefuehlt !== false && j && Number.isFinite(j.gefuehlt);
    if (mitJetzt) {
      const z = el("div", "wj");
      z.append(el("span", null, grad(this.#gemessen ?? j.grad)), symbol(j.bild));
      w.append(z);
    }
    if (mitGef) {
      const z = el("div", null, `${en ? "Feels like" : "Fühlt sich an wie"} ${grad(j.gefuehlt)}`);
      z.style.marginTop = ".5em";
      w.append(z);
    }
    const anzahl = Number.isInteger(e.tage) ? Math.min(7, Math.max(0, e.tage)) : 5;
    const tage = (Array.isArray(d.tage) ? d.tage : [])
      .filter((t) => t && typeof t === "object" && /^\d{4}-\d{2}-\d{2}$/.test(t.datum) && t.datum >= this.#heute)
      .slice(0, anzahl);
    if (!tage.length) return;
    const l = en ? "en-GB" : "de-DE";
    const fWt = new Intl.DateTimeFormat(l, { weekday: "short", timeZone: "UTC" });
    const raster = el("div", "vt" + (mitJetzt || mitGef ? "" : " o0"));
    raster.style.setProperty("--n", String(tage.length));
    for (const t of tage) {
      const [y, m, tag] = t.datum.split("-").map(Number);
      const name = t.datum === this.#heute ? (en ? "Today" : "Heute") : fWt.format(new Date(Date.UTC(y, m - 1, tag))).replace(".", "").slice(0, 3);
      const sp = el("div");
      sp.append(name, symbol(t.bild));
      if (e.regen !== false && Number.isFinite(t.regen)) sp.append(el("small", null, `${Math.round(t.regen)} %`));
      sp.append(grad(t.max), el("i", null, grad(t.min)));
      raster.append(sp);
    }
    w.append(raster);
  }
}
customElements.get("kd-wetter") || customElements.define("kd-wetter", KdWetter);
