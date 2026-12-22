// <kd-werte>: Messwerte als kleine Pillen, z. B. Stromverbrauch und Außentemperatur.
// Bekommt über die Eigenschaft "zustand":
// {einstellungen: {werte, beschriftung, pille}, daten: {zeit, werte: [{id, name, symbol, wert, einheit, stellen, grenze, farbe}]}, sprache}
const NS_WERTE = "http://www.w3.org/2000/svg";
const BILD_WERTE = {
  Blitz: "M13 2L5 14h6l-1 8 8-12h-6z",
  Sonne: "M12 8a4 4 0 1 0 0 8 4 4 0 0 0 0-8zM12 2v3M12 19v3M2 12h3M19 12h3M5 5l2 2M17 17l2 2M5 19l2-2M17 7l2-2",
  Batterie: "M3 8h15v8H3zM21 11v2M6 11v2M9 11v2",
  Thermometer: "M10 13V5a2 2 0 1 1 4 0v8a4 4 0 1 1-4 0zM12 9v8",
  Tropfen: "M12 3c4 5 6 8 6 11a6 6 0 0 1-12 0c0-3 2-6 6-11z",
  Haus: "M3 11l9-8 9 8M5 10v10h14V10",
  Flamme: "M12 3c1 4 6 6 6 11a6 6 0 0 1-12 0c0-2 1-4 3-5 0 2 1 3 2 3 1-3 0-6 1-9z",
  Auto: "M4 16v-4l2-5h12l2 5v4zM4 16v3M20 16v3M7 13h.01M17 13h.01",
};
const VERALTET = 5 * 60000; // danach kein Wert mehr, lieber nichts als etwas Falsches

class KdWerte extends HTMLElement {
  #z = {};
  #sig = null;
  #takt = null;
  #w = null;

  constructor() {
    super();
    this.attachShadow({ mode: "open" }).innerHTML = `<style>
      :host{display:block;height:100%}
      .w{height:100%;overflow:hidden;display:flex;flex-wrap:wrap;gap:.5em;align-content:flex-start;justify-content:inherit}
      .p{display:inline-flex;align-items:center;gap:.4em;font-size:.85em;line-height:1.2;white-space:nowrap;font-variant-numeric:tabular-nums}
      .rund .p{background:rgb(0 0 0/.35);border-radius:2em;padding:.4em .9em .4em .7em}
      .p b{font-weight:500}
      .p span{opacity:.8;font-size:.85em}
      svg{width:1.15em;height:1.15em;flex:none;fill:none;stroke:currentColor;stroke-width:2;stroke-linejoin:round;stroke-linecap:round}
      .h{font-size:.7em;opacity:.7}
    </style><div class="w"></div>`;
    this.#w = this.shadowRoot.querySelector(".w");
  }

  set zustand(z) {
    this.#z = z && typeof z === "object" ? z : {};
    this.#zeichnen();
  }
  connectedCallback() { this.#minute(); }
  disconnectedCallback() { clearTimeout(this.#takt); }

  // fällt der Nachschub aus, verschwinden veraltete Werte
  #minute = () => {
    clearTimeout(this.#takt);
    this.#zeichnen();
    this.#takt = setTimeout(this.#minute, 60000);
  };

  #bauen() {
    const en = this.#z.sprache === "en", d = this.#z.daten, e = this.#z.einstellungen || {};
    if (!d || !Array.isArray(d.werte)) return { h: en ? "Home Assistant not set up yet" : "Home Assistant noch nicht eingerichtet" };
    const alt = !(Date.now() - Date.parse(d.zeit) < VERALTET);
    const l = en ? "en-GB" : "de-DE";
    const liste = d.werte.filter((w) => w && typeof w === "object" && (!Array.isArray(e.werte) || e.werte.includes(w.id)));
    if (!liste.length) return { h: en ? "No values selected" : "Keine Werte ausgewählt" };
    return {
      rund: e.pille !== false,
      p: liste.map((w) => {
        const zahl = Number.isFinite(w.wert), st = Number.isInteger(w.stellen) ? Math.min(3, Math.max(0, w.stellen)) : 0;
        const text = alt || w.wert === null || w.wert === undefined ? "–"
          : zahl ? new Intl.NumberFormat(l, { minimumFractionDigits: st, maximumFractionDigits: st }).format(w.wert) : String(w.wert);
        return {
          s: Object.hasOwn(BILD_WERTE, w.symbol) ? w.symbol : null,
          n: e.beschriftung === true && typeof w.name === "string" ? w.name : "",
          t: text + (text !== "–" && w.einheit ? ` ${w.einheit}` : ""),
          f: !alt && zahl && Number.isFinite(w.grenze) && w.wert >= w.grenze && /^#[0-9a-f]{6}$/i.test(w.farbe) ? w.farbe : "",
        };
      }),
    };
  }

  #zeichnen() {
    try {
      const m = this.#bauen(), sig = JSON.stringify(m);
      if (sig === this.#sig) return;
      this.#sig = sig;
      this.#w.replaceChildren();
      this.#w.classList.toggle("rund", !!m.rund);
      this.#w.style.justifyContent = { center: "center", right: "flex-end" }[getComputedStyle(this).textAlign] || "flex-start";
      if (m.h) {
        const h = document.createElement("div");
        h.className = "h";
        h.textContent = m.h;
        this.#w.append(h);
        return;
      }
      for (const p of m.p) {
        const e = document.createElement("div");
        e.className = "p";
        if (p.f) e.style.color = p.f;
        if (p.s) {
          const s = document.createElementNS(NS_WERTE, "svg"), pfad = document.createElementNS(NS_WERTE, "path");
          s.setAttribute("viewBox", "0 0 24 24");
          pfad.setAttribute("d", BILD_WERTE[p.s]);
          s.append(pfad);
          e.append(s);
        }
        if (p.n) e.append(Object.assign(document.createElement("span"), { textContent: p.n }));
        e.append(Object.assign(document.createElement("b"), { textContent: p.t }));
        this.#w.append(e);
      }
    } catch (f) {
      console.error("kd-werte", f);
      this.#w.replaceChildren();
    }
  }
}
customElements.get("kd-werte") || customElements.define("kd-werte", KdWerte);
