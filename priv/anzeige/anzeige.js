// Zeichnet einen Bildschirm. Wird auf dem Gerät, in der Vorschau und im Editor benutzt.
export const FELD = 30, BREITE = 1080, HOEHE = 1920;

const farbe = (hex, deckkraft) => {
  const n = parseInt(hex.slice(1), 16);
  return `rgb(${n >> 16} ${(n >> 8) & 255} ${n & 255} / ${deckkraft / 100})`;
};

export const adresse = (stand, basis, n) => `${basis}${n}?v=${(stand.dateien[n] || "").slice(0, 12)}`;

export const laden = (stand, basis, module) =>
  Promise.all([...new Set(module)].map((m) => import(adresse(stand, basis, `kd-${m}.js`)).catch((f) => console.error("Modul", m, f))));

// basis: Ordner der Dateien. stand.dateien: Name -> Prüfsumme (hängt an der Adresse, damit Neues sofort gilt)
export async function zeichnen(buehne, stand, basis) {
  await laden(stand, basis, stand.module.map((m) => m.modul));
  sofort(buehne, stand, basis);
}

// Bildwechsel mit kurzer Überblendung. Erst wenn das neue Bild fertig geladen ist, verschwindet das
// alte; danach bleibt nur eins im Speicher.
async function hintergrund(grund, url, dunkel) {
  const schleier = grund.kdSchleier ??= grund.appendChild(document.createElement("div"));
  schleier.style.cssText = `position:absolute;inset:0;background:rgb(0 0 0/${dunkel})`;
  if (grund.kdUrl === url) return;
  grund.kdUrl = url;
  const alt = [...grund.children].filter((e) => e !== schleier);
  if (!url) return alt.forEach((e) => e.remove());
  const bild = new Image();
  bild.src = url;
  bild.alt = "";
  bild.style.cssText = "position:absolute;inset:0;width:100%;height:100%;object-fit:cover";
  try { await bild.decode(); } catch { if (grund.kdUrl === url) grund.kdUrl = undefined; return; }
  if (grund.kdUrl !== url) return; // inzwischen gilt schon das nächste
  grund.insertBefore(bild, schleier);
  if (alt.length && !document.hidden) await bild.animate([{ opacity: 0 }, { opacity: 1 }], 1400).finished.catch(() => {});
  for (const e of alt) e.remove();
}

// Wie zeichnen, wenn alle Module schon geladen sind
export function sofort(buehne, stand, basis) {
  let grund = buehne.querySelector(":scope > .kd-grund");
  if (!grund) {
    grund = document.createElement("div");
    grund.className = "kd-grund";
    grund.style.cssText = "position:absolute;inset:0;background:#000";
    buehne.prepend(grund);
  }
  hintergrund(grund, stand.hintergrund ? adresse(stand, basis, stand.hintergrund) : null, (stand.dunkel ?? 0) / 100);

  const da = new Map([...buehne.children].filter((e) => e.dataset.id).map((e) => [e.dataset.id, e]));
  const neu = new Set(stand.module.map((m) => m.id));
  for (const [id, e] of da) if (!neu.has(id)) e.remove();

  stand.module.forEach((m, i) => {
    // Ein Fehler in einem Modul lässt nur dieses leer
    try {
      const art = `kd-${m.modul}`;
      let e = da.get(m.id);
      if (e && e.firstElementChild?.localName !== art) { e.remove(); e = null; }
      if (!e) {
        e = document.createElement("div");
        e.dataset.id = m.id;
        e.append(document.createElement(art));
      }
      const s = m.stil;
      const css = `position:absolute;overflow:hidden;box-sizing:border-box;` +
        `left:${m.x * FELD}px;top:${m.y * FELD}px;width:${m.b * FELD}px;height:${m.h * FELD}px;` +
        `font-size:${s.groesse * 0.28}px;color:${s.farbe};text-align:${s.ausrichtung};` +
        (stand.hintergrund ? "text-shadow:0 1px 4px rgb(0 0 0/.5);" : "") + (m.zu ? "opacity:.25;" : "") +
        (s.deckkraft ? `background:${farbe(s.flaeche, s.deckkraft)};border-radius:14px;padding:.6em;` : "");
      // nur anfassen, was sich geändert hat
      if (e.kdCss !== css) e.style.cssText = e.kdCss = css;
      const zustand = {
        einstellungen: m.einstellungen, daten: stand.daten[stand.bedarf[m.modul]] ?? null,
        sprache: stand.sprache, zeitzone: stand.zeitzone,
      };
      if (stand.messwerte?.includes(m.modul)) zustand.werte = stand.daten.werte ?? null;
      const text = JSON.stringify(zustand);
      if (e.kdZustand !== text) {
        e.kdZustand = text;
        e.firstElementChild.zustand = zustand;
      }
      // Platz 0 gehört dem Hintergrund
      if (buehne.children[i + 1] !== e) buehne.insertBefore(e, buehne.children[i + 1] ?? null);
    } catch (f) {
      console.error("Modul", m.modul, f);
    }
  });
}
