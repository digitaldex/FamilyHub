// <kd-status>: Statusleiste. Links offene Fenster und andere aktive Zustände, rechts Messwerte.
// Bekommt über die Eigenschaft "zustand":
// {einstellungen: {zustaende, fenster, alles_zu, werte, streifen}, sprache,
//  daten: {zeit, zustaende: [{id, name, art, symbol, farbe, aktiv}], werte: [wie bei kd-werte]}}
const NS_STATUS = "http://www.w3.org/2000/svg";
const BILD_STATUS = {
  Fenster: "M4 3h16v18H4zM12 3v18M4 12h16",
  "Tür": "M6 21V3h12v18M3 21h18M14 12h.01",
  Schild: "M12 3l8 3v6c0 5-3.5 8-8 9-4.5-1-8-4-8-9V6z",
  Waschmaschine: "M4 3h16v18H4zM4 7h16M7 5h.01M12 9.5a4.5 4.5 0 1 0 0 9 4.5 4.5 0 0 0 0-9z",
  "Spülmaschine": "M4 3h16v18H4zM4 8h16M8 5.5h4M8 12v5M12 12v5M16 12v5",
  Glocke: "M6 17V11a6 6 0 0 1 12 0v6l2 1H4zM10 21h4",
  Licht: "M9 18h6M10 21h4M12 3a6 6 0 0 0-3.5 11l.5 1.5h6l.5-1.5A6 6 0 0 0 12 3z",
  Blitz: "M13 2L5 14h6l-1 8 8-12h-6z",
  Sonne: "M12 8a4 4 0 1 0 0 8 4 4 0 0 0 0-8zM12 2v3M12 19v3M2 12h3M19 12h3M5 5l2 2M17 17l2 2M5 19l2-2M17 7l2-2",
  Batterie: "M3 8h15v8H3zM21 11v2M6 11v2M9 11v2",
  Thermometer: "M10 13V5a2 2 0 1 1 4 0v8a4 4 0 1 1-4 0zM12 9v8",
  Tropfen: "M12 3c4 5 6 8 6 11a6 6 0 0 1-12 0c0-3 2-6 6-11z",
  Haus: "M3 11l9-8 9 8M5 10v10h14V10",
  Flamme: "M12 3c1 4 6 6 6 11a6 6 0 0 1-12 0c0-2 1-4 3-5 0 2 1 3 2 3 1-3 0-6 1-9z",
  Auto: "M4 16v-4l2-5h12l2 5v4zM4 16v3M20 16v3M7 13h.01M17 13h.01",
};
const VERALTET_STATUS = 5 * 60000; // danach lieber nichts als „Alle Fenster zu“, wenn es nicht stimmt
const GELB = "#ffc04d";
const farbe = (f, sonst = "") => (/^#[0-9a-f]{6}$/i.test(f) ? f : sonst);

class KdStatus extends HTMLElement {
  #z = {};
  #sig = null;
  #takt = null;
  #w = null;

  constructor() {
    super();
    this.attachShadow({ mode: "open" }).innerHTML = `<style>
      :host{display:block;height:100%}
      .w{box-sizing:border-box;height:100%;overflow:hidden;display:flex;align-items:center;gap:1.6em}
      .streifen{padding:0 1.1em;background:rgb(0 0 0/.45)}
      .l,.r{display:flex;align-items:center;gap:1.4em;min-width:0}
      .l{flex:1 1 auto}
      .r{flex:none}
      .p{display:inline-flex;align-items:center;gap:.5em;min-width:0;font-size:.85em;line-height:1.3;white-space:nowrap;font-variant-numeric:tabular-nums}
      .p b{font-weight:500;overflow:hidden;text-overflow:ellipsis}
      .l .p:not(:first-child){flex:none}
      .leise{opacity:.65}
      svg{width:1.25em;height:1.25em;flex:none;fill:none;stroke:currentColor;stroke-width:2;stroke-linejoin:round;stroke-linecap:round}
    </style><div class="w"><div class="l"></div><div class="r"></div></div>`;
    this.#w = this.shadowRoot.querySelector(".w");
  }

  set zustand(z) {
    this.#z = z && typeof z === "object" ? z : {};
    this.#zeichnen();
  }
  connectedCallback() { this.#minute(); }
  disconnectedCallback() { clearTimeout(this.#takt); }

  #minute = () => {
    clearTimeout(this.#takt);
    this.#zeichnen();
    this.#takt = setTimeout(this.#minute, 60000);
  };

  #bauen() {
    const en = this.#z.sprache === "en", d = this.#z.daten, e = this.#z.einstellungen || {};
    const streifen = e.streifen !== false;
    const hinweis = (t) => ({ streifen, l: [{ s: null, t, leise: true }], r: [] });
    if (!d) return hinweis(en ? "Home Assistant not set up yet" : "Home Assistant noch nicht eingerichtet");
    const gewaehlt = (liste, wahl) => (Array.isArray(liste) ? liste : []).filter((x) => x && typeof x === "object" && (!Array.isArray(wahl) || wahl.includes(x.id)));
    const zustaende = gewaehlt(d.zustaende, e.zustaende), werte = gewaehlt(d.werte, e.werte);
    if (!zustaende.length && !werte.length) return hinweis(en ? "Nothing selected" : "Noch nichts ausgewählt");
    if (!(Date.now() - Date.parse(d.zeit) < VERALTET_STATUS)) return hinweis(en ? "No current data" : "Keine aktuellen Daten");

    const l = [], fenster = zustaende.filter((z) => z.art === "Fenster"), offen = fenster.filter((z) => z.aktiv === true);
    if (offen.length) {
      const anzahl = e.fenster === "Nur Anzahl" || offen.length >= 4;
      const n = offen.length;
      l.push({
        s: n === 1 ? offen[0].symbol : "Fenster",
        t: anzahl ? (en ? `${n} open` : `${n} offen`) : `${en ? "Open" : "Offen"}: ${offen.map((z) => z.name).join(", ")}`,
        f: farbe(offen[0].farbe, GELB),
      });
    } else if (fenster.some((z) => z.aktiv !== false)) {
      // Ein Kontakt antwortet nicht: nicht behaupten, alles sei zu
      l.push({ s: "Fenster", t: en ? "Windows: unknown" : "Fenster: unbekannt", leise: true });
    } else if (fenster.length && e.alles_zu !== false) {
      l.push({ s: "Fenster", t: en ? "All windows closed" : "Alle Fenster zu", leise: true });
    }
    for (const z of zustaende) if (z.art !== "Fenster" && z.aktiv === true) l.push({ s: z.symbol, t: String(z.name), f: farbe(z.farbe) });

    const r = werte.map((w) => {
      const zahl = Number.isFinite(w.wert), st = Number.isInteger(w.stellen) ? Math.min(3, Math.max(0, w.stellen)) : 0;
      const text = w.wert === null || w.wert === undefined ? "–"
        : zahl ? new Intl.NumberFormat(en ? "en-GB" : "de-DE", { minimumFractionDigits: st, maximumFractionDigits: st }).format(w.wert) : String(w.wert);
      return {
        s: w.symbol,
        t: text + (text !== "–" && w.einheit ? ` ${w.einheit}` : ""),
        f: zahl && Number.isFinite(w.grenze) && w.wert >= w.grenze ? farbe(w.farbe) : "",
      };
    });
    return { streifen, l, r };
  }

  #stueck(p) {
    const e = document.createElement("div");
    e.className = p.leise ? "p leise" : "p";
    if (p.f) e.style.color = p.f;
    if (Object.hasOwn(BILD_STATUS, p.s)) {
      const s = document.createElementNS(NS_STATUS, "svg"), pfad = document.createElementNS(NS_STATUS, "path");
      s.setAttribute("viewBox", "0 0 24 24");
      pfad.setAttribute("d", BILD_STATUS[p.s]);
      s.append(pfad);
      e.append(s);
    }
    e.append(Object.assign(document.createElement("b"), { textContent: p.t }));
    return e;
  }

  #zeichnen() {
    try {
      const m = this.#bauen(), sig = JSON.stringify(m);
      if (sig === this.#sig) return;
      this.#sig = sig;
      this.#w.classList.toggle("streifen", m.streifen);
      this.#w.children[0].replaceChildren(...m.l.map((p) => this.#stueck(p)));
      this.#w.children[1].replaceChildren(...m.r.map((p) => this.#stueck(p)));
    } catch (f) {
      console.error("kd-status", f);
      for (const c of this.#w.children) c.replaceChildren();
    }
  }
}
customElements.get("kd-status") || customElements.define("kd-status", KdStatus);
