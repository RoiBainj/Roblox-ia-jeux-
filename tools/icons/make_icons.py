"""
Jeu d'icônes de Roblox AI Studio / Developer City (source modifiable).

Style unique (règle « icônes cohérentes » du skill roblox-ui-polish) :
  - grille 24 × 24, marge de 2, trait de 2,25 aux bouts et angles arrondis ;
  - blanc pur, sans dégradé : Roblox les teinte avec ImageColor3 (couleur du texte du bouton,
    corail pour l'accent) ;
  - même niveau de détail partout : contours, au plus un petit élément plein (point, étincelle).

Écrit assets/icons/svg/<nom>.svg et assets/icons/sheet.html (planche d'aperçu + export PNG
256 px par le navigateur : voir tools/icons/README dans le changelog).
Usage : python tools/icons/make_icons.py
"""

import json
import os

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "assets", "icons")
SVG_DIR = os.path.join(OUT, "svg")

STROKE = 2.25

# Chaque icône : liste d'éléments SVG (trait blanc par défaut ; fill="#fff" pour les pleins).
ICONS = {
    # --- AI Studio
    "studio": [  # étincelle IA (assistant)
        '<path d="M12 3.5 13.9 9.1 19.5 11 13.9 12.9 12 18.5 10.1 12.9 4.5 11 10.1 9.1Z"/>',
        '<path d="M19 3v3M17.5 4.5h3" />',
    ],
    "game": [  # manette : jeu complet
        '<path d="M7 7.5h10a4.5 4.5 0 0 1 4.4 5.4l-.9 4.3a2.2 2.2 0 0 1-3.8 1L14.6 16H9.4l-2.1 2.2a2.2 2.2 0 0 1-3.8-1l-.9-4.3A4.5 4.5 0 0 1 7 7.5Z"/>',
        '<path d="M7.5 10.5v3M6 12h3"/>',
        '<circle cx="16.5" cy="11" r="1" fill="#fff" stroke="none"/>',
        '<circle cx="15" cy="13.5" r="1" fill="#fff" stroke="none"/>',
    ],
    "mechanic": [  # engrenage : mécanique
        '<circle cx="12" cy="12" r="3"/>',
        '<path d="M12 2.8v2.6M12 18.6v2.6M21.2 12h-2.6M5.4 12H2.8M18.5 5.5l-1.8 1.8M7.3 16.7l-1.8 1.8M18.5 18.5l-1.8-1.8M7.3 7.3 5.5 5.5"/>',
        '<circle cx="12" cy="12" r="6.6"/>',
    ],
    "plus": ['<path d="M12 5v14M5 12h14"/>'],
    "history": [
        '<path d="M3.8 12a8.2 8.2 0 1 0 2.4-5.8"/>',
        '<path d="M3.5 3.8v4.6h4.6"/>',
        '<path d="M12 7.8V12l3 2"/>',
    ],
    "catalog": [
        '<rect x="3.5" y="3.5" width="7" height="7" rx="1.6"/>',
        '<rect x="13.5" y="3.5" width="7" height="7" rx="1.6"/>',
        '<rect x="3.5" y="13.5" width="7" height="7" rx="1.6"/>',
        '<rect x="13.5" y="13.5" width="7" height="7" rx="1.6"/>',
    ],
    "send": [  # flèche d'envoi (composer)
        '<path d="M4 11.5 20 4l-6.5 16-2.6-6.9Z"/>',
        '<path d="M10.9 13.1 20 4"/>',
    ],
    "generate": [  # baguette : générer maintenant
        '<path d="M4 20 15 9"/>',
        '<path d="m13 7 4 4"/>',
        '<path d="M18 2.8v3.4M16.3 4.5h3.4M20.5 9.5v2M19.5 10.5h2M9 3.5v2M8 4.5h2"/>',
    ],
    "stop": ['<rect x="5.5" y="5.5" width="13" height="13" rx="2.5"/>'],
    "close": ['<path d="M6.5 6.5l11 11M17.5 6.5l-11 11"/>'],
    "check": ['<path d="M4.5 12.5 9.5 17.5 19.5 7"/>'],
    # --- jeu généré (HUD)
    "replay": [
        '<path d="M20 12a8 8 0 1 1-2.4-5.7"/>',
        '<path d="M20.2 3.5v4.8h-4.8"/>',
    ],
    "exit": [
        '<path d="M14 4.5H6.5a2 2 0 0 0-2 2v11a2 2 0 0 0 2 2H14"/>',
        '<path d="M10 12h10.5M17 8.5l3.5 3.5-3.5 3.5"/>',
    ],
    "target": [  # objectif
        '<circle cx="12" cy="12" r="8.5"/>',
        '<circle cx="12" cy="12" r="4.5"/>',
        '<circle cx="12" cy="12" r="1.3" fill="#fff" stroke="none"/>',
    ],
    "gem": [  # objet à ramasser
        '<path d="M7 4h10l4 5.5L12 20.5 3 9.5Z"/>',
        '<path d="M3 9.5h18M9.5 4 8 9.5l4 11 4-11L14.5 4"/>',
    ],
    "heart": [
        '<path d="M12 20s-7.8-4.6-8.5-10A4.6 4.6 0 0 1 12 7a4.6 4.6 0 0 1 8.5 3c-.7 5.4-8.5 10-8.5 10Z"/>',
    ],
    "timer": [
        '<circle cx="12" cy="13.5" r="7.5"/>',
        '<path d="M12 13.5V9.5M9.5 2.8h5M18.6 6.4l1.4-1.4"/>',
    ],
    "flag": [  # point de contrôle / fonder
        '<path d="M5.5 21V3.5"/>',
        '<path d="M5.5 4.5h12l-2.5 4 2.5 4h-12"/>',
    ],
    "trophy": [
        '<path d="M7.5 4h9v5a4.5 4.5 0 0 1-9 0Z"/>',
        '<path d="M7.5 6H4.5v1.5A3 3 0 0 0 7.7 10.4M16.5 6h3v1.5a3 3 0 0 1-3.2 2.9"/>',
        '<path d="M12 13.5V17M8.5 20.5h7M9.5 17h5"/>',
    ],
    # --- Developer City
    "building": [  # studios
        '<path d="M4 20.5V8l6-3.5v16"/>',
        '<path d="M10 20.5V10l10 3v7.5"/>',
        '<path d="M2.5 20.5h19M14 15.5h2.5M14 18h2.5M6.5 11h1M6.5 14h1M6.5 17h1"/>',
    ],
    "user-plus": [  # inviter
        '<circle cx="9.5" cy="8" r="3.8"/>',
        '<path d="M2.8 20a6.7 6.7 0 0 1 13.4 0"/>',
        '<path d="M19 8.5v6M16 11.5h6"/>',
    ],
    "user-minus": [  # exclure
        '<circle cx="9.5" cy="8" r="3.8"/>',
        '<path d="M2.8 20a6.7 6.7 0 0 1 13.4 0"/>',
        '<path d="M16 11.5h6"/>',
    ],
    "knock": [  # demander à rejoindre
        '<circle cx="9.5" cy="8" r="3.8"/>',
        '<path d="M2.8 20a6.7 6.7 0 0 1 13.4 0"/>',
        '<path d="M16.5 9.5a2.5 2.5 0 1 1 3.4 2.3c-.6.3-.9.8-.9 1.4v.3"/>',
        '<circle cx="19" cy="17" r="1.1" fill="#fff" stroke="none"/>',
    ],
    "edit": [
        '<path d="M15.5 4.5l4 4L8.5 19.5H4.5v-4Z"/>',
        '<path d="M13 7l4 4"/>',
    ],
    "bell": [  # notification / invitation
        '<path d="M6 16.5V11a6 6 0 0 1 12 0v5.5l1.5 2h-15Z"/>',
        '<path d="M10 20.5a2.2 2.2 0 0 0 4 0"/>',
    ],
    "pin": [  # bandeau de zone
        '<path d="M12 21s-6.5-6-6.5-11a6.5 6.5 0 0 1 13 0c0 5-6.5 11-6.5 11Z"/>',
        '<circle cx="12" cy="10" r="2.3"/>',
    ],
    "bolt": [  # transport rapide
        '<path d="M13.5 2.5 5 13.5h6.5l-1 8 8.5-11h-6.5Z"/>',
    ],
    "info": [  # fiche vendeur / stand
        '<circle cx="12" cy="12" r="8.5"/>',
        '<path d="M12 11v5.5"/>',
        '<circle cx="12" cy="7.8" r="1.2" fill="#fff" stroke="none"/>',
    ],
}


def svg(elements):
    body = "\n  ".join(elements)
    return (
        '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" width="256" height="256" '
        f'fill="none" stroke="#fff" stroke-width="{STROKE}" stroke-linecap="round" stroke-linejoin="round">\n  '
        f"{body}\n</svg>\n"
    )


def main():
    os.makedirs(SVG_DIR, exist_ok=True)
    sources = {}
    for name, elements in ICONS.items():
        text = svg(elements)
        sources[name] = text
        with open(os.path.join(SVG_DIR, name + ".svg"), "w", encoding="utf-8") as f:
            f.write(text)
    # planche d'aperçu : fond du thème (UITheme.Colors.panel) + teintes réelles (texte, corail)
    cells = "\n".join(
        f'<figure><div class="a">{s}</div><div class="b">{s}</div><figcaption>{n}</figcaption></figure>'
        for n, s in sources.items()
    )
    html = f"""<!DOCTYPE html>
<html lang="fr"><head><meta charset="utf-8"><title>Icônes · Roblox AI Studio</title>
<style>
body{{margin:0;padding:32px;background:#1a1918;color:#f0eee6;font:14px system-ui,sans-serif}}
h1{{font-size:18px;font-weight:600;margin:0 0 4px}} p{{color:#a3a199;margin:0 0 24px}}
main{{display:grid;grid-template-columns:repeat(auto-fill,minmax(132px,1fr));gap:12px}}
figure{{margin:0;background:#262624;border:1px solid #464440;border-radius:10px;padding:14px 10px 10px;text-align:center}}
figure div{{display:inline-block;width:40px;height:40px;margin:0 4px}}
figure svg{{width:100%;height:100%}}
.a svg{{stroke:#f0eee6}} .b svg{{stroke:#d97757}} .a svg [fill="#fff"]{{fill:#f0eee6}} .b svg [fill="#fff"]{{fill:#d97757}}
figcaption{{font:12px ui-monospace,Consolas,monospace;color:#a3a199;margin-top:8px}}
</style></head><body>
<h1>Icônes · Roblox AI Studio / Developer City</h1>
<p>{len(sources)} icônes, grille 24, trait {STROKE}, blanches dans les PNG (teintées par Roblox). Ici : couleur du texte et corail.</p>
<main>
{cells}
</main>
<script>window.ICONS = {json.dumps(sources)};</script>
</body></html>
"""
    with open(os.path.join(OUT, "sheet.html"), "w", encoding="utf-8") as f:
        f.write(html)
    print(len(sources), "icônes ->", SVG_DIR)


if __name__ == "__main__":
    main()
