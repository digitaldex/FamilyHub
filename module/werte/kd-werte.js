// <kd-werte>: Messwerte als kleine Pillen, z. B. Stromverbrauch und Außentemperatur.
// Bekommt über die Eigenschaft "zustand":
// {einstellungen: {werte, beschriftung, pille}, daten: {zeit, werte: [{id, name, symbol, wert, einheit, stellen, grenze, farbe}]}, sprache}
const NS_WERTE = "http://www.w3.org/2000/svg";
// gefüllt, in der Textfarbe; feste Zeichnungen, nie Texte aus Daten
const BILD_WERTE = {
  Blitz: '<path stroke="currentColor" stroke-width="1.5" stroke-linejoin="round" d="M13.5 2L5 13.5h6L9.8 22 19 10h-6.2z"/>',
  Sonne: '<circle cx="12" cy="12" r="5"/><path fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" d="M12 1.8v2M12 20.2v2M1.8 12h2M20.2 12h2M4.8 4.8l1.4 1.4M17.8 17.8l1.4 1.4M4.8 19.2l1.4-1.4M17.8 6.2l1.4-1.4"/>',
  Batterie: '<path d="M3.5 6h14a2 2 0 0 1 2 2v8a2 2 0 0 1-2 2h-14a2 2 0 0 1-2-2V8a2 2 0 0 1 2-2zM3.5 8v8h14V8zM20.5 9.5h1a1 1 0 0 1 1 1v3a1 1 0 0 1-1 1h-1z"/><path d="M5 9.5h8v5H5z"/>',
  Thermometer: '<path opacity=".35" d="M12 3a2 2 0 0 1 2 2v9.3a4 4 0 1 1-4 0V5a2 2 0 0 1 2-2z"/><path d="M12 1.5A3.5 3.5 0 0 1 15.5 5v8.5a5.5 5.5 0 1 1-7 0V5A3.5 3.5 0 0 1 12 1.5zM12 3.5A1.5 1.5 0 0 0 10.5 5v9.600a3.5 3.5 0 1 0 3 0V5A1.5 1.5 0 0 0 12 3.5z"/><path d="M11 8h2v7.5a2.5 2.5 0 1 1-2 0z"/>',
  Tropfen: '<path d="M12 1.8c4.5 5.4 7.2 9 7.2 12.7a7.2 7.2 0 0 1-14.4 0C4.8 10.8 7.5 7.2 12 1.8zM8.6 14a1 1 0 0 0-2 .2 5.4 5.4 0 0 0 4.3 5.3 1 1 0 0 0 .4-2A3.4 3.4 0 0 1 8.6 14z"/>',
  Haus: '<path d="M12 1.9a1.5 1.5 0 0 1 1 .4l9 8.2a1 1 0 0 1-.7 1.7H20V20a2 2 0 0 1-2 2h-3.5v-6.5h-5V22H6a2 2 0 0 1-2-2v-7.8H2.7A1 1 0 0 1 2 10.5l9-8.2a1.5 1.5 0 0 1 1-.4z"/>',
  Flamme: '<path d="M12.3 1.5c.9 4.2 6.7 6.4 6.7 12.7a7 7 0 0 1-14 0c0-2.7 1.3-4.8 3.2-6.1.1 1.7.7 2.7 1.7 3 .9-3 .3-6.3 2.4-9.6zM12 13c-.2 1.8-2.7 2.5-2.7 5a2.7 2.7 0 0 0 5.4 0c0-2-1.9-2.8-2.7-5z"/>',
  Auto: '<path d="M7 4.5h10a2 2 0 0 1 1.9 1.3L20.5 10A2.5 2.5 0 0 1 22 12.3V20a1 1 0 0 1-1 1h-1.5a1 1 0 0 1-1-1v-1.5h-13V20a1 1 0 0 1-1 1H3a1 1 0 0 1-1-1v-7.7A2.5 2.5 0 0 1 3.5 10l1.6-4.2A2 2 0 0 1 7 4.5zM7.2 6.5L5.9 10h12.2l-1.3-3.5zM6 12.7a1.5 1.5 0 1 0 0 3 1.5 1.5 0 0 0 0-3zM18 12.7a1.5 1.5 0 1 0 0 3 1.5 1.5 0 0 0 0-3z"/>',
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
      svg{width:1.2em;height:1.2em;flex:none;fill:currentColor;fill-rule:evenodd}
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
          const s = document.createElementNS(NS_WERTE, "svg");
          s.setAttribute("viewBox", "0 0 24 24");
          s.innerHTML = BILD_WERTE[p.s];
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
