// Verbindet das Backend (LiveView) und zeigt die Vorschau mit denselben Modulen wie der Fernseher.
import { zeichnen, BREITE, HOEHE } from "/anzeige/anzeige.js";
import { Editor } from "/editor.js";

const Vorschau = {
  mounted() {
    this.groesse = new ResizeObserver(() => this.passen());
    this.groesse.observe(this.el);
    this.updated();
  },
  updated() {
    this.passen();
    if (this.alt === this.el.dataset.stand) return;
    this.alt = this.el.dataset.stand;
    zeichnen(this.el.firstElementChild, JSON.parse(this.alt), "/anzeige/");
  },
  destroyed() { this.groesse.disconnect(); },
  passen() { this.el.firstElementChild.style.transform = `scale(${this.el.clientWidth / BREITE})`; },
};

// Ganzer Bildschirm im Browserfenster, siehe bildschirm_live.ex
const Bildschirm = {
  mounted() {
    [this.buehne, this.leiste, this.hinweis] = this.el.children;
    this.passen = () => {
      const k = Math.min(innerWidth / BREITE, innerHeight / HOEHE);
      this.buehne.style.transform = `translate(${(innerWidth - BREITE * k) / 2}px,${(innerHeight - HOEHE * k) / 2}px) scale(${k})`;
    };
    // Leiste und Mauszeiger verschwinden, wenn die Maus 3 Sekunden ruht
    this.regung = () => {
      this.el.classList.add("wach");
      clearTimeout(this.ruhe);
      this.ruhe = setTimeout(() => this.el.classList.remove("wach"), 3000);
    };
    addEventListener("resize", this.passen);
    addEventListener("pointermove", this.regung);
    this.leiste.querySelector("button").onclick = () =>
      document.fullscreenElement ? document.exitFullscreen() : document.documentElement.requestFullscreen();
    // Messwerte kommen einzeln, ohne den ganzen Stand
    this.handleEvent("werte", (w) => {
      if (!this.stand) return;
      this.stand.daten.werte = w;
      zeichnen(this.buehne, this.stand, "/anzeige/");
    });
    this.passen();
    this.regung();
    this.updated();
  },
  updated() {
    if (this.alt === this.el.dataset.stand) return;
    const neu = JSON.parse(this.el.dataset.stand);
    // Neue Programmversion: angemeldete Module lassen sich nur durch Neuladen ersetzen
    const programm = (s) => JSON.stringify(Object.entries(s.dateien).filter(([n]) => n.endsWith(".js")).sort());
    if (this.alt && programm(JSON.parse(this.alt)) !== programm(neu)) return location.reload();
    this.alt = this.el.dataset.stand;
    // „Bildschirm aus“ ist im Browser ein schwarzes Bild
    this.stand = neu;
    this.buehne.hidden = neu.schirm === false;
    zeichnen(this.buehne, neu, "/anzeige/");
  },
  // kurze Aussetzer nicht anzeigen
  disconnected() { this.warten = setTimeout(() => (this.hinweis.hidden = false), 5000); },
  reconnected() { clearTimeout(this.warten); this.hinweis.hidden = true; },
  destroyed() { removeEventListener("resize", this.passen); removeEventListener("pointermove", this.regung); },
};

// window.LiveView und window.Phoenix kommen aus den mitgelieferten Dateien von Phoenix
const csrf = document.querySelector("meta[name=csrf-token]").content;
const live = new window.LiveView.LiveSocket("/live", window.Phoenix.Socket, { params: { _csrf_token: csrf }, hooks: { Vorschau, Bildschirm, Editor } });
live.connect();
window.liveSocket = live; // für Fehlersuche und Browser-Tests
