// <kd-wlan>: QR-Code zum Verbinden mit dem Gäste-WLAN.
// Bekommt über die Eigenschaft "zustand": {einstellungen: {titel, name}, daten: {name, qr}, sprache, zeitzone}
// daten.qr: Zeilen aus 0/1, quadratisch, ohne Rand
const NS_WLAN = "http://www.w3.org/2000/svg";

class KdWlan extends HTMLElement {
  #teile = null;

  constructor() {
    super();
    this.attachShadow({ mode: "open" }).innerHTML = `<style>
      :host{display:block;height:100%}
      .r{height:100%;display:flex;flex-direction:column}
      .t,.n{flex:none;font-size:.6em;text-align:center;line-height:1.8;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
      .q{flex:1 1 0;min-height:0}
      svg{display:block;width:100%;height:100%;shape-rendering:crispEdges}
      .h{font-size:.7em;opacity:.7}
      [hidden]{display:none!important}
    </style><div class="r"><div class="t"></div><div class="q"></div><div class="n"></div></div><div class="h" hidden></div>`;
    const s = this.shadowRoot;
    const svg = document.createElementNS(NS_WLAN, "svg");
    svg.setAttribute("shape-rendering", "crispEdges");
    const grund = document.createElementNS(NS_WLAN, "rect");
    grund.setAttribute("fill", "#fff");
    const pfad = document.createElementNS(NS_WLAN, "path");
    pfad.setAttribute("fill", "#000");
    svg.append(grund, pfad);
    s.querySelector(".q").append(svg);
    this.#teile = {
      rahmen: s.querySelector(".r"), titel: s.querySelector(".t"), name: s.querySelector(".n"),
      hinweis: s.querySelector(".h"), svg, grund, pfad,
    };
  }

  set zustand(z) {
    const t = this.#teile;
    try {
      const e = z && z.einstellungen && typeof z.einstellungen === "object" ? z.einstellungen : {};
      const d = z && z.daten && typeof z.daten === "object" ? z.daten : null;
      const zeilen = d && Array.isArray(d.qr) && d.qr.length > 0 && d.qr.length <= 177 ? d.qr : null;
      t.rahmen.hidden = !zeilen;
      t.hinweis.hidden = !!zeilen;
      if (!zeilen) {
        t.hinweis.textContent = z && z.sprache === "en" ? "No Wi-Fi set up yet" : "Noch kein WLAN eingerichtet";
        return;
      }
      const n = zeilen.length, g = n + 8; // 4 Module Rand ringsum
      let pfad = "";
      for (let y = 0; y < n; y++) {
        const zeile = typeof zeilen[y] === "string" ? zeilen[y] : "";
        for (let x = 0; x < n && x < zeile.length; x++) {
          if (zeile[x] === "1") pfad += `M${x + 4} ${y + 4}h1v1h-1z`;
        }
      }
      t.svg.setAttribute("viewBox", `0 0 ${g} ${g}`);
      t.grund.setAttribute("width", g);
      t.grund.setAttribute("height", g);
      t.pfad.setAttribute("d", pfad);
      const titel = typeof e.titel === "string" ? e.titel : "";
      t.titel.textContent = titel;
      t.titel.hidden = !titel;
      const name = e.name === true && typeof d.name === "string" ? d.name : "";
      t.name.textContent = name;
      t.name.hidden = !name;
    } catch (f) {
      console.error("kd-wlan", f);
    }
  }
}
customElements.get("kd-wlan") || customElements.define("kd-wlan", KdWlan);
