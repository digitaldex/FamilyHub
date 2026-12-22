// <kd-text>: freier Text (Notiz oder Überschrift).
// Bekommt über die Eigenschaft "zustand": {einstellungen: {text}, daten, sprache, zeitzone}
class KdText extends HTMLElement {
  #teil = null;

  constructor() {
    super();
    this.attachShadow({ mode: "open" }).innerHTML = `<style>
      :host{display:block;height:100%}
      div{white-space:pre-wrap;overflow-wrap:anywhere}
    </style><div></div>`;
    this.#teil = this.shadowRoot.querySelector("div");
  }

  set zustand(z) {
    const t = z && z.einstellungen ? z.einstellungen.text : "";
    const text = typeof t === "string" ? t : "";
    if (this.#teil.textContent !== text) this.#teil.textContent = text;
  }
}
customElements.get("kd-text") || customElements.define("kd-text", KdText);
