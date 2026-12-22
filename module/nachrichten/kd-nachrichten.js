// <kd-nachrichten>: Schlagzeilen aus Feeds.
// Bekommt über die Eigenschaft "zustand": {einstellungen: {anzahl, text, quelle}, daten: [{titel, text, quelle, zeit}], sprache, zeitzone}
// Tempo in Schriftgrößen je Sekunde
const TEMPO = { Langsam: 0.45, Mittel: 0.8, Schnell: 1.4 };

class KdNachrichten extends HTMLElement {
  #z = {};
  #takt = null;
  #beob = null;
  #wurzel = null;
  #eintraege = []; // {zeile, ms, quelle, alt}
  #versteckt = [];
  #lauf = { sig: null };
  #gemerkt = 0;

  constructor() {
    super();
    this.attachShadow({ mode: "open" }).innerHTML = `<style>
      :host{display:block;height:100%}
      .w{height:100%;overflow:hidden}
      .na{padding-bottom:.8em}
      .na b{font-weight:500;font-size:.75em;display:block}
      .na small{color:inherit;font-size:.54em;opacity:.75;display:block}
      .na p{margin:0;font-size:.63em;opacity:.92;display:-webkit-box;-webkit-line-clamp:3;-webkit-box-orient:vertical;overflow:hidden}
      .h{font-size:.7em;opacity:.7}
      [hidden]{display:none!important}
    </style><div class="w"></div>`;
    this.#wurzel = this.shadowRoot.querySelector(".w");
  }

  set zustand(z) {
    this.#z = z && typeof z === "object" ? z : {};
    try {
      this.#zeichnen();
    } catch (f) {
      console.error("kd-nachrichten", f);
      this.#wurzel.replaceChildren();
    }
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
    this.#anhalten();
  }

  #zeichnen() {
    const en = this.#z.sprache === "en";
    const e = this.#z.einstellungen && typeof this.#z.einstellungen === "object" ? this.#z.einstellungen : {};
    const w = this.#wurzel;
    const stelle = this.#stelle();
    this.#anhalten();
    this.#gemerkt = stelle;
    w.replaceChildren();
    this.#eintraege = [];
    this.#versteckt = [];
    const d = this.#z.daten;
    if (!Array.isArray(d)) {
      const h = document.createElement("div");
      h.className = "h";
      h.textContent = en ? "No news feed set up yet" : "Noch kein Nachrichtenfeed eingerichtet";
      w.append(h);
      return;
    }
    const anzahl = Number.isInteger(e.anzahl) ? Math.min(30, Math.max(1, e.anzahl)) : 5;
    const mitText = e.text !== false, mitQuelle = e.quelle !== false;
    const gut = d.filter((m) => m && typeof m === "object" && typeof m.titel === "string" && m.titel).slice(0, anzahl);
    // Die Liste steht zweimal untereinander, damit der Übergang beim Scrollen nahtlos ist
    const band = document.createElement("div");
    band.append(this.#liste(gut, mitText, mitQuelle), this.#liste(gut, mitText, mitQuelle));
    band.lastElementChild.hidden = true;
    w.append(band);
    this.#auffrischen();
    if (this.isConnected) this.#passen();
  }

  #liste(meldungen, mitText, mitQuelle) {
    const liste = document.createElement("div");
    for (const m of meldungen) {
      const zeile = document.createElement("div");
      zeile.className = "na";
      const titel = document.createElement("b");
      titel.textContent = m.titel;
      zeile.append(titel);
      if (mitQuelle) {
        const klein = document.createElement("small");
        const ms = typeof m.zeit === "string" ? Date.parse(m.zeit) : NaN;
        this.#eintraege.push({
          zeile: klein, ms: Number.isFinite(ms) ? ms : null,
          quelle: typeof m.quelle === "string" ? m.quelle : "", alt: null,
        });
        zeile.append(klein);
      }
      if (mitText && typeof m.text === "string" && m.text) {
        const p = document.createElement("p");
        p.textContent = m.text;
        zeile.append(p);
      }
      liste.append(zeile);
    }
    return liste;
  }

  #alter(ms) {
    if (ms === null) return "";
    const en = this.#z.sprache === "en";
    const min = Math.max(0, Math.floor((Date.now() - ms) / 60000));
    if (min < 1) return en ? "just now" : "gerade eben";
    if (min < 60) return en ? `${min} min ago` : `vor ${min} Min.`;
    const std = Math.floor(min / 60);
    if (std < 24) return en ? `${std} hr ago` : `vor ${std} Std.`;
    const t = Math.floor(std / 24);
    return en ? `${t} ${t === 1 ? "day" : "days"} ago` : `vor ${t} ${t === 1 ? "Tag" : "Tagen"}`;
  }

  // nur geänderte Texte anfassen
  #auffrischen() {
    for (const k of this.#eintraege) {
      const text = [k.quelle, this.#alter(k.ms)].filter(Boolean).join(" · ");
      if (k.alt !== text) k.zeile.textContent = k.alt = text;
    }
  }

  #minute = () => {
    clearTimeout(this.#takt);
    try {
      this.#auffrischen();
    } catch (f) {
      console.error("kd-nachrichten", f);
    }
    this.#takt = setTimeout(this.#minute, 60000 - (Date.now() % 60000) + 50);
  };

  // Passt nicht alles hinein, läuft die Liste langsam nach oben und beginnt nahtlos von vorn.
  // Ohne Scrollen verschwinden Meldungen, die nicht ganz hineinpassen.
  #passen() {
    const w = this.#wurzel, [band] = w.children, liste = band?.firstElementChild;
    if (!liste) return;
    for (const e of this.#versteckt) e.hidden = false;
    this.#versteckt = [];
    const platz = w.clientHeight, hoehe = liste.offsetHeight;
    if (!(platz > 0)) return;
    const e = this.#z.einstellungen || {};
    if (e.scrollen !== false) {
      const laeuft = hoehe > platz + 1;
      const tempo = (TEMPO[e.tempo] ?? TEMPO.Langsam) * parseFloat(getComputedStyle(this).fontSize);
      const sig = laeuft ? `${hoehe} ${tempo}` : "";
      if (sig === this.#lauf.sig) return;
      const bisher = this.#stelle();
      this.#anhalten();
      band.lastElementChild.hidden = !laeuft;
      if (!laeuft) return;
      // Nur eine Verschiebung: Das übernimmt die Grafikeinheit, der Text wird nicht neu gezeichnet
      const a = band.animate([{ transform: "translateY(0)" }, { transform: `translateY(${-hoehe}px)` }],
        { duration: (hoehe / tempo) * 1000, iterations: Infinity, delay: bisher ? 0 : 5000 });
      // Nach neuen Meldungen dort weiterlesen, wo man war
      if (bisher) a.currentTime = ((bisher % hoehe) / tempo) * 1000;
      this.#lauf = { sig, a, hoehe, tempo };
      return;
    }
    this.#anhalten();
    band.lastElementChild.hidden = true;
    const grenze = w.getBoundingClientRect().bottom + 1;
    this.#versteckt = [...liste.children].filter((z) => z.getBoundingClientRect().bottom > grenze);
    for (const z of this.#versteckt) z.hidden = true;
  }

  // bisher zurückgelegte Pixel im laufenden Durchgang
  #stelle() {
    const { a, hoehe, tempo } = this.#lauf;
    return a ? (Math.max(0, (a.currentTime ?? 0) - a.effect.getTiming().delay) / 1000 * tempo) % hoehe : this.#gemerkt;
  }
  #anhalten() {
    this.#lauf.a?.cancel();
    this.#lauf = { sig: null };
    this.#gemerkt = 0;
  }
}
customElements.get("kd-nachrichten") || customElements.define("kd-nachrichten", KdNachrichten);
