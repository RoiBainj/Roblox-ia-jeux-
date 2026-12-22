"""
Découpe la planche d'icônes sur fond vert (assets/icones_ia/planche.webp, grille 4 × 4) en 16 PNG
transparents de 256 px (assets/logos/png/<nom>.png, envoyés avec les logos), + sheet.png de contrôle.

Usage : python tools/icons/cut_sheet.py   (Pillow, numpy, scipy)
"""

import os

import numpy as np
from PIL import Image
from scipy import ndimage

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SRC = os.path.join(ROOT, "assets", "icones_ia", "planche.webp")
OUT = os.path.join(ROOT, "assets", "logos", "png")
NAMES = [
    "robot", "robot-code", "robot-pense", "robot-fete",
    "terminal", "code", "discussion", "envoyer",
    "etincelles", "reseau", "puce", "cerveau",
    "baguette", "liste", "insecte", "fusee",
]
SIZE, MARGIN = 256, 8

rgb = np.asarray(Image.open(SRC).convert("RGB")).astype(float)
bg = np.median(np.concatenate([rgb[:6].reshape(-1, 3), rgb[-6:].reshape(-1, 3)]), axis=0)
excess = rgb[..., 1] - np.maximum(rgb[..., 0], rgb[..., 2])
full = bg[1] - max(bg[0], bg[2])

# Le vert n'est retiré que s'il touche le fond : les petits détails verts des dessins restent.
green = excess > 12
labels, _ = ndimage.label(green, structure=np.ones((3, 3)))
strong = np.bincount(labels.ravel(), weights=(excess > full * 0.6).ravel())
strong[0] = 0
keyed = ndimage.binary_dilation(strong[labels] > 8, iterations=1)
# réseau (3e rangée, 2e colonne) : aucun vert dans le dessin, tout le vert vient du fond
quarter = rgb.shape[0] // 4
keyed[2 * quarter:3 * quarter, quarter:2 * quarter] |= green[2 * quarter:3 * quarter, quarter:2 * quarter]

LOW, HIGH = 6, full * 0.93
alpha = np.where(keyed, 1 - np.clip((excess - LOW) / (HIGH - LOW), 0, 1), 1.0)
safe = np.maximum(alpha, 0.02)[..., None]
color = np.where(keyed[..., None], (rgb - (1 - alpha[..., None]) * bg) / safe, rgb)
color = np.clip(color, 0, 255)
# reste de reflet vert sur les bords
limit = np.maximum(color[..., 0], color[..., 2])
color[..., 1] = np.where(keyed, np.minimum(color[..., 1], limit), color[..., 1])
alpha[alpha < 0.04] = 0
# le verre de la loupe (dernière rangée, 3e colonne) laissait voir le fond vert : on le teinte en bleu
glass = np.zeros(excess.shape, bool)
glass[3 * quarter:, 2 * quarter:3 * quarter] = True
glass &= ~keyed & (excess > 8)
color[glass] = color[glass][:, [0, 2, 1]]
rgba = np.dstack([color, alpha * 255]).round().astype(np.uint8)

os.makedirs(OUT, exist_ok=True)
cell = rgba.shape[0] // 4
sheet = Image.new("RGBA", (4 * SIZE * 2, 4 * SIZE), (31, 33, 51, 255))
sheet.paste((236, 236, 242, 255), (4 * SIZE, 0, 8 * SIZE, 4 * SIZE))
for i, name in enumerate(NAMES):
    row, col = divmod(i, 4)
    part = rgba[row * cell:(row + 1) * cell, col * cell:(col + 1) * cell]
    ys, xs = np.where(part[..., 3] > 20)
    x0, x1, y0, y1 = xs.min(), xs.max() + 1, ys.min(), ys.max() + 1
    side = max(x1 - x0, y1 - y0)
    img = Image.new("RGBA", (side, side), (0, 0, 0, 0))
    img.paste(Image.fromarray(part[y0:y1, x0:x1]), ((side - (x1 - x0)) // 2, (side - (y1 - y0)) // 2))
    inner = SIZE - 2 * MARGIN
    img = img.convert("RGBa").resize((inner, inner), Image.LANCZOS).convert("RGBA")
    final = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    final.paste(img, (MARGIN, MARGIN))
    final.save(os.path.join(OUT, name + ".png"))
    for shift in (0, 4 * SIZE):
        sheet.alpha_composite(final, (col * SIZE + shift, row * SIZE))
    print(name, (x0, y0, x1, y1), "touche le bord" if min(x0, y0) == 0 or max(x1, y1) == cell else "")
sheet.convert("RGB").save(os.path.join(ROOT, "assets", "icones_ia", "sheet.png"))
