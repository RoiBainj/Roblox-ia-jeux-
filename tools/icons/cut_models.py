"""
Découpe la planche des 5 modèles IA (assets/icones_ia/modeles.webp, fond blanc) en logos carrés
transparents : assets/logos/png3d/ia_<nom>.png (512 px).
Le fond blanc est retiré depuis les bords ; un trou blanc fermé reste, sauf ceux de HOLES.
"""
import os
import numpy as np
from PIL import Image
from scipy import ndimage

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
NAMES = ["pixie", "nova", "atlas", "orion", "zenith"]
SIZE, PAD = 512, 14
# trous à vider aussi (coordonnées dans la planche) : boucle de l'anneau d'Orion
HOLES = [(1400, 180)]

im = Image.open(os.path.join(ROOT, "assets", "icones_ia", "modeles.webp")).convert("RGB")
rgb = np.asarray(im).astype(np.float32)
light = rgb.min(axis=2) > 225
labels, _ = ndimage.label(light)
back = np.isin(labels, np.unique(np.concatenate([labels[0], labels[-1], labels[:, 0], labels[:, -1]])[
    np.concatenate([labels[0], labels[-1], labels[:, 0], labels[:, -1]]) > 0]))
for x, y in HOLES:
    if labels[y, x]:
        back |= labels == labels[y, x]
solid = ndimage.binary_opening(~back, iterations=2)
parts, n = ndimage.label(solid)
sizes = ndimage.sum(solid, parts, range(1, n + 1))
keep = sorted((int(i) + 1 for i in np.argsort(sizes)[-5:]), key=lambda i: ndimage.center_of_mass(parts == i)[1])
assert len(keep) == 5, "5 robots attendus"
INK = np.array([4, 10, 48], np.float32)  # contour bleu nuit de la planche
for name, i in zip(NAMES, keep):
    mask = parts == i
    ys, xs = np.where(mask)
    y0, y1, x0, x1 = ys.min() - 4, ys.max() + 5, xs.min() - 4, xs.max() + 5
    y0, x0 = max(y0, 0), max(x0, 0)
    m, c = mask[y0:y1, x0:x1], rgb[y0:y1, x0:x1].copy()
    # bord : la frange claire prend la couleur du contour, puis un léger lissage
    edge = m & ~ndimage.binary_erosion(m, iterations=3)
    c[edge] = INK
    c[~m] = INK
    alpha = np.clip(ndimage.gaussian_filter(m.astype(np.float32), 0.8), 0, 1)
    out = Image.fromarray(np.dstack([c, alpha * 255]).astype(np.uint8), "RGBA")
    k = (SIZE - 2 * PAD) / max(out.size)
    out = out.resize((round(out.width * k), round(out.height * k)), Image.LANCZOS)
    square = Image.new("RGBA", (SIZE, SIZE), (*INK.astype(int), 0))
    square.paste(out, ((SIZE - out.width) // 2, (SIZE - out.height) // 2))
    square.save(os.path.join(ROOT, "assets", "logos", "png3d", f"ia_{name}.png"))
    print(name, out.size)
