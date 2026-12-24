"""
Images des fonds animés (assets/fx/*.png), blanches et teintées en jeu par ImageColor3 :
rayons, halo, étoile à 4 branches, anneau, faisceau de projecteur ; plus les 3 cadres du tunnel.
coin.png, star.png (16 images de rotation, grille 4 x 4) et gear_*.png viennent de Blender.
Usage : python tools/icons/make_fx.py      Envoi : tools/roblox/upload_ui_assets.py fx
"""
import math
import os

import numpy as np
from PIL import Image, ImageDraw

OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))), "assets", "fx")


def save(name, alpha):
    a = (np.clip(alpha, 0, 1) * 255).astype("uint8")
    white = np.full_like(a, 255)
    Image.fromarray(np.dstack([white, white, white, a]), "RGBA").save(os.path.join(OUT, name + ".png"))


def grid(n):
    c = (np.arange(n) + 0.5) / n * 2 - 1
    x, y = np.meshgrid(c, c)
    return x, y, np.hypot(x, y)


x, y, r = grid(1024)
turn = (np.arctan2(y, x) / (2 * math.pi) % 1) * 14 % 1
edge = np.minimum(turn, 0.5 - turn) * np.maximum(r, 0.02) * 2 * math.pi / 14 * 512  # bord adouci (px)
fall = np.interp(r, [0.08, 0.45, 1], [0.95, 0.4, 0])
save("rays", np.clip(edge + 0.5, 0, 1) * fall)

x, y, r = grid(256)
save("glow", np.clip(1 - r, 0, 1) ** 1.8)
save("ring", np.clip((0.07 - np.abs(r - 0.9)) / 0.05, 0, 1))
save("star4", np.clip((1 - np.sqrt(np.abs(x)) - np.sqrt(np.abs(y))) * 14, 0, 1))

h, w = 512, 256
yy = (np.arange(h) + 0.5)[:, None] / h  # 0 en haut (loin), 1 en bas (lampe)
xx = np.abs((np.arange(w) + 0.5)[None, :] / w * 2 - 1)
half = 0.1 + 0.85 * (1 - yy)
save("cone", np.clip((half - xx) / 0.12, 0, 1) * yy ** 1.2)

for name, color in {"orange": "#FFC24D", "red": "#FF5B6E", "blue": "#4FB4FF"}.items():
    k = 2.6  # dessiné grand puis réduit : bords lisses
    im = Image.new("RGBA", (int(760 * k), int(530 * k)), color + "00")
    d = ImageDraw.Draw(im)

    def box(out, col, width):
        a = (30 - out - width / 2) * k
        d.rounded_rectangle([a, a, im.width - a, im.height - a], (44 + width / 2) * k, outline=col, width=int(width * k))

    box(0, "#1A1628", 27)
    box(0, color, 19)
    box(4, "#FFF3E0", 4)
    for i, dot in enumerate(["#FF5B6E", "#FFC96B", "#5CF08A"]):
        cx, cy = (76 + i * 34) * k, 70 * k
        for radius, col in ((14, "#1A1628"), (10, dot)):
            d.ellipse([cx - radius * k, cy - radius * k, cx + radius * k, cy + radius * k], fill=col)
    im.resize((912, 636), Image.LANCZOS).save(os.path.join(OUT, f"screen_{name}.png"))
