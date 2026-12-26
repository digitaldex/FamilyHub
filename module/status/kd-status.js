// <kd-status>: Statusleiste. Links offene Fenster und andere aktive Zustände, rechts Messwerte.
// Bekommt über die Eigenschaft "zustand":
// {einstellungen: {zustaende, fenster, alles_zu, werte, streifen}, sprache,
//  daten: {zeit, zustaende: [{id, name, art, symbol, farbe, aktiv}], werte: [wie bei kd-werte]}}
const NS_STATUS = "http://www.w3.org/2000/svg";
// gefüllt, in der Textfarbe; feste Zeichnungen, nie Texte aus Daten
const BILD_STATUS = {
  Fenster: '<path opacity=".35" d="M4 3h16v18H4z"/><path d="M4.5 1.5h15a2 2 0 0 1 2 2v17a2 2 0 0 1-2 2h-15a2 2 0 0 1-2-2v-17a2 2 0 0 1 2-2zM5 4v7h6V4zM13 4v7h6V4zM5 13v7h6v-7zM13 13v7h6v-7z"/>',
  "Fenster offen": '<path opacity=".3" d="M4 3h16v17H4z"/><path d="M4.5 1.5h15a2 2 0 0 1 2 2v17h-7.5v-2H19V4H5v3H2.5V3.5a2 2 0 0 1 2-2z"/><path d="M2.5 3.2L12 6.8V23l-9.5-3zM4.7 6.5v11.9l5.1 1.6V8.4z"/>',
  "Tür": '<path opacity=".3" d="M6 3h13v18H6z"/><path d="M5 1.5h14a1.5 1.5 0 0 1 1.5 1.5v17.5H22v2h-8v-2h4V4H9L5 2.5z"/><path d="M4 2l9 3v18.5L4 21zM10 12.2a1.2 1.2 0 1 0 0 2.4 1.2 1.2 0 0 0 0-2.4z"/>',
  Schild: '<path d="M12 1.5l9 3.3v6.7c0 5.5-3.8 9.5-9 11-5.2-1.5-9-5.5-9-11V4.8zM16.3 8.2l-5.5 5.7-2.9-2.8-1.6 1.7 4.5 4.4 7.1-7.3z"/>',
  Waschmaschine: '<path d="M5.5 1.5h13a2 2 0 0 1 2 2v17a2 2 0 0 1-2 2h-13a2 2 0 0 1-2-2v-17a2 2 0 0 1 2-2zM12 8.2a5.8 5.8 0 1 0 0 11.6 5.8 5.8 0 0 0 0-11.6zM7 3.7a1.1 1.1 0 1 0 0 2.2 1.1 1.1 0 0 0 0-2.2zM13 4v1.7h5V4z"/><path d="M7.8 13.8c1.4-1 2.8-1 4.2 0s2.8 1 4.2 0a4.2 4.2 0 0 1-8.4 0z"/>',
  "Spülmaschine": '<path d="M12 5.5a6.5 6.5 0 1 0 0 13 6.5 6.5 0 0 0 0-13zM12 7.3a4.7 4.7 0 1 1 0 9.4 4.7 4.7 0 0 1 0-9.4z"/><circle cx="12" cy="12" r="3"/><path d="M.8 3h1.1v4h.7V3h1.1v4h.7V3h.8v5.3c0 .9-.5 1.5-1.2 1.8V21H1.9V10.1C1.2 9.8.8 9.2.8 8.3zM20.2 21V3c1.9.5 3 2.9 3 6.5 0 1.9-.5 3-1.2 3.5v8z"/>',
  Glocke: '<path d="M12 1.5a1.5 1.5 0 0 1 1.5 1.5v.7A6.5 6.5 0 0 1 18.5 10v5l1.8 2.3a1 1 0 0 1-.8 1.7h-15a1 1 0 0 1-.8-1.7L5.5 15v-5a6.5 6.5 0 0 1 5-6.3V3A1.5 1.5 0 0 1 12 1.5zM9.5 20.3h5a2.5 2.5 0 0 1-5 0z"/>',
  Licht: '<path d="M12 1.5a7 7 0 0 1 4.2 12.6c-.8.6-1.2 1.3-1.2 2.1v.3H9v-.3c0-.8-.4-1.5-1.2-2.1A7 7 0 0 1 12 1.5zM9 18h6v1.5a1 1 0 0 1-1 1h-.3a1.8 1.8 0 0 1-3.4 0H10a1 1 0 0 1-1-1z"/>',
  Blitz: '<path stroke="currentColor" stroke-width="1.5" stroke-linejoin="round" d="M13.5 2L5 13.5h6L9.8 22 19 10h-6.2z"/>',
  Sonne: '<circle cx="12" cy="12" r="5"/><path fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" d="M12 1.8v2M12 20.2v2M1.8 12h2M20.2 12h2M4.8 4.8l1.4 1.4M17.8 17.8l1.4 1.4M4.8 19.2l1.4-1.4M17.8 6.2l1.4-1.4"/>',
  Batterie: '<path d="M3.5 6h14a2 2 0 0 1 2 2v8a2 2 0 0 1-2 2h-14a2 2 0 0 1-2-2V8a2 2 0 0 1 2-2zM3.5 8v8h14V8zM20.5 9.5h1a1 1 0 0 1 1 1v3a1 1 0 0 1-1 1h-1z"/><path d="M5 9.5h8v5H5z"/>',
  Thermometer: '<path opacity=".35" d="M12 3a2 2 0 0 1 2 2v9.3a4 4 0 1 1-4 0V5a2 2 0 0 1 2-2z"/><path d="M12 1.5A3.5 3.5 0 0 1 15.5 5v8.5a5.5 5.5 0 1 1-7 0V5A3.5 3.5 0 0 1 12 1.5zM12 3.5A1.5 1.5 0 0 0 10.5 5v9.600a3.5 3.5 0 1 0 3 0V5A1.5 1.5 0 0 0 12 3.5z"/><path d="M11 8h2v7.5a2.5 2.5 0 1 1-2 0z"/>',
  Tropfen: '<path d="M12 1.8c4.5 5.4 7.2 9 7.2 12.7a7.2 7.2 0 0 1-14.4 0C4.8 10.8 7.5 7.2 12 1.8zM8.6 14a1 1 0 0 0-2 .2 5.4 5.4 0 0 0 4.3 5.3 1 1 0 0 0 .4-2A3.4 3.4 0 0 1 8.6 14z"/>',
  Haus: '<path d="M12 1.9a1.5 1.5 0 0 1 1 .4l9 8.2a1 1 0 0 1-.7 1.7H20V20a2 2 0 0 1-2 2h-3.5v-6.5h-5V22H6a2 2 0 0 1-2-2v-7.8H2.7A1 1 0 0 1 2 10.5l9-8.2a1.5 1.5 0 0 1 1-.4z"/>',
  Flamme: '<path d="M12.3 1.5c.9 4.2 6.7 6.4 6.7 12.7a7 7 0 0 1-14 0c0-2.7 1.3-4.8 3.2-6.1.1 1.7.7 2.7 1.7 3 .9-3 .3-6.3 2.4-9.6zM12 13c-.2 1.8-2.7 2.5-2.7 5a2.7 2.7 0 0 0 5.4 0c0-2-1.9-2.8-2.7-5z"/>',
  Auto: '<path d="M7 4.5h10a2 2 0 0 1 1.9 1.3L20.5 10A2.5 2.5 0 0 1 22 12.3V20a1 1 0 0 1-1 1h-1.5a1 1 0 0 1-1-1v-1.5h-13V20a1 1 0 0 1-1 1H3a1 1 0 0 1-1-1v-7.7A2.5 2.5 0 0 1 3.5 10l1.6-4.2A2 2 0 0 1 7 4.5zM7.2 6.5L5.9 10h12.2l-1.3-3.5zM6 12.7a1.5 1.5 0 1 0 0 3 1.5 1.5 0 0 0 0-3zM18 12.7a1.5 1.5 0 1 0 0 3 1.5 1.5 0 0 0 0-3z"/>',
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
      svg{width:1.35em;height:1.35em;flex:none;fill:currentColor;fill-rule:evenodd}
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
        s: n > 1 || offen[0].symbol === "Fenster" ? "Fenster offen" : offen[0].symbol,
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
      const s = document.createElementNS(NS_STATUS, "svg");
      s.setAttribute("viewBox", "0 0 24 24");
      s.innerHTML = BILD_STATUS[p.s];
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
