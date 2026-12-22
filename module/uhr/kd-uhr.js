// <kd-uhr>: Uhrzeit und Datum.
// Bekommt über die Eigenschaft "zustand": {einstellungen: {sekunden, datum}, sprache, zeitzone}
class KdUhr extends HTMLElement {
  #z = { einstellungen: {} };
  #takt = null;
  #alt = {};
  #teile = null;

  constructor() {
    super();
    this.attachShadow({ mode: "open" }).innerHTML = `<style>
      :host{display:block}
      .zeit{font-size:3.2em;font-weight:300;line-height:1;font-variant-numeric:tabular-nums;white-space:nowrap}
      sup{font-size:.34em;margin-left:.3em;vertical-align:1.15em;line-height:0}
      .datum{margin-top:.5em}
      [hidden]{display:none}
    </style><div class="zeit"><span></span><sup></sup></div><div class="datum"></div>`;
    const s = this.shadowRoot;
    this.#teile = { zeit: s.querySelector("span"), sek: s.querySelector("sup"), datum: s.querySelector(".datum") };
  }

  set zustand(z) {
    this.#z = z;
    const l = z.sprache === "en" ? "en-GB" : "de-DE", timeZone = z.zeitzone;
    this.fZeit = new Intl.DateTimeFormat(l, { hour: "2-digit", minute: "2-digit", second: "2-digit", hourCycle: "h23", timeZone });
    this.fDatum = new Intl.DateTimeFormat(l, { weekday: "long", day: "numeric", month: "long", timeZone });
    this.#teile.sek.hidden = !z.einstellungen.sekunden;
    this.#teile.datum.hidden = !z.einstellungen.datum;
    if (this.isConnected) this.#ticken();
  }

  connectedCallback() {
    document.addEventListener("visibilitychange", this.#ticken);
    if (this.fZeit) this.#ticken();
  }

  disconnectedCallback() {
    document.removeEventListener("visibilitychange", this.#ticken);
    clearTimeout(this.#takt);
  }

  #ticken = () => {
    clearTimeout(this.#takt);
    // Bei ausgeschaltetem Bildschirm ruht die Uhr
    if (document.hidden || !this.fZeit) return;
    const jetzt = new Date();
    const t = Object.fromEntries(this.fZeit.formatToParts(jetzt).map((p) => [p.type, p.value]));
    this.#setze("zeit", `${t.hour}:${t.minute}`);
    if (this.#z.einstellungen.sekunden) this.#setze("sek", t.second);
    if (this.#z.einstellungen.datum) this.#setze("datum", this.fDatum.format(jetzt).replace(",", ""));
    // ohne Sekunden reicht es, einmal je Minute aufzuwachen
    const schritt = this.#z.einstellungen.sekunden ? 1000 : 60000;
    this.#takt = setTimeout(this.#ticken, schritt - (Date.now() % schritt) + 5);
  };

  // nur anfassen, was sich geändert hat
  #setze(teil, text) {
    if (this.#alt[teil] !== text) this.#teile[teil].textContent = this.#alt[teil] = text;
  }
}
customElements.get("kd-uhr") || customElements.define("kd-uhr", KdUhr);
