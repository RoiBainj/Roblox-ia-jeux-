"""
Logos en couleur de Roblox AI Studio (source modifiable, dessins originaux).

Style unique : grille 64 x 64, contour sombre de 4 aux angles arrondis, aplats, une ombre plus foncée
en bas à droite, un reflet blanc en haut à gauche. Écrit assets/logos/svg/*.svg, puis les PNG 256 px
transparents (Chrome sans fenêtre + Pillow) et la planche assets/logos/sheet.png.
Usage : python tools/icons/make_logos.py
"""

import os
import subprocess
import tempfile

from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "assets", "logos")
CHROME = os.environ.get("CHROME", r"C:\Program Files\Google\Chrome\Application\chrome.exe")
INK = "#1a1628"
SIZE = 256


def p(d, fill="none", extra=""):
    """Forme au contour sombre."""
    return f'<path d="{d}" fill="{fill}" {extra}/>'


def flat(d, fill):
    """Aplat sans contour (ombre, reflet)."""
    return f'<path d="{d}" fill="{fill}" stroke="none"/>'


def line(d, color, width):
    return f'<path d="{d}" fill="none" stroke="{color}" stroke-width="{width}"/>'


def c(x, y, r, fill):
    return f'<circle cx="{x}" cy="{y}" r="{r}" fill="{fill}"/>'


LOGOS = {
    "devbux": [
        p("M32 14 54 26.5V48L32 60.5 10 48V26.5Z", "#c47a12"),
        p("M32 3.5 54 16V38.5L32 51 10 38.5V16Z", "#ffc22e"),
        flat("M32 10.5 47.5 19.5V35L32 44 16.5 35V19.5Z", "#ffe08a"),
        line("M26 18.5H31.5A8.75 8.75 0 0 1 31.5 36H26Z", "#8a4d04", 5.5),
    ],
    "visites": [
        p("M4 32Q32 2 60 32 32 62 4 32Z", "#ffffff"),
        flat("M9 34Q32 58 55 34 32 50 9 34Z", "#cfdcf5"),
        c(32, 32, 12, "#3f98fa"), '<circle cx="32" cy="32" r="5" fill="#1a1628" stroke="none"/>',
        '<circle cx="28" cy="27.5" r="3" fill="#fff" stroke="none"/>',
    ],
    "boutique": [
        line("M17 28C17 4 47 4 47 28", INK, 11), line("M17 28C17 4 47 4 47 28", "#dff1ff", 4),
        p("M6 26H58L52 56Q51 59 48 59H16Q13 59 12 56Z", "#ff5fa8"),
        flat("M10.5 47H53.5L51 56H13Z", "#d93a86"), p("M4 24H60V33H4Z", "#ff8cc2"),
        p("M22 40V51M32 40V51M42 40V51"),
    ],
    "studios": [
        p("M8 58V20L32 6V58Z", "#eef4ff"), flat("M25 12 30 9V56H25Z", "#c5d3ee"),
        p("M32 24H56V58H32Z", "#ffb52e"), flat("M49 26H54V56H49Z", "#dd8a10"),
        p("M15 25H23V32H15ZM15 39H23V46H15Z", "#58b7ff"), p("M40 58V45H48V58", "#7a4210"), p("M39 32H49V38H39Z", "#fff3c4"),
    ],
    "jeux": [
        p("M18 16H46C55 16 60 26 60 40 60 52 52 54 47 47L43 42H21L17 47C12 54 4 52 4 40 4 26 9 16 18 16Z", "#f4f1ff"),
        flat("M6.5 41C8 50 13 50 16 45L20 39.5H44L48 45C51 50 56 50 57.5 41 57 57 49 52 45.5 47L42.5 44H21.5L18.5 47C15 52 7 57 6.5 41Z", "#c8bdf2"),
        line("M20 23V35M14 29H26", INK, 6), c(43, 25, 4, "#ff5fa8"), c(50, 32, 4, "#3ddc8c"),
    ],
    "assistant": [
        p("M32 5V14"), c(32, 6, 4, "#ffc22e"), p("M4 32H12V44H4ZM52 32H60V44H52Z", "#ff8f5c"),
        p("M18 14H46Q54 14 54 22V48Q54 56 46 56H18Q10 56 10 48V22Q10 14 18 14Z", "#f4f7ff"),
        flat("M12 47H52Q52 54 46 54H18Q12 54 12 47Z", "#c5d3ee"),
        p("M17 23H47V41H17Z", "#2b2746"), line("M25 29V34M39 29V34", "#58e0ff", 5), line("M28 48H36", INK, 4),
    ],
    "projets": [
        p("M5 16Q5 12 9 12H25L31 19H54Q58 19 58 23V34H5Z", "#e5930f"), p("M14 20H50V40H14Z", "#ffffff"),
        p("M5 29H59L55 53Q54.5 56 51 56H9Q5.5 56 5 53Z", "#ffc22e"), flat("M7 47H54L53 53Q52.5 54 51 54H9Q7 54 7 52Z", "#eb9d14"),
    ],
    "bloxhub": [
        p("M5 14Q5 9 10 9H54Q59 9 59 14V50Q59 55 54 55H10Q5 55 5 50Z", "#f4f7ff"),
        p("M5 14Q5 9 10 9H54Q59 9 59 14V21H5Z", "#3f98fa"),
        '<circle cx="13" cy="15" r="2.5" fill="#fff" stroke="none"/><circle cx="21" cy="15" r="2.5" fill="#fff" stroke="none"/>',
        p("M25 27 44 38 25 49Z", "#ff5fa8"),
    ],
    "stats": [
        p("M6 38H20V57H6Z", "#ff5fa8"), p("M25 26H39V57H25Z", "#ffc22e"), p("M44 10H58V57H44Z", "#3ddc8c"),
        flat("M15 40H18V55H15Z", "#d93a86"), flat("M34 28H37V55H34Z", "#e5930f"), flat("M53 12H56V55H53Z", "#1fae68"),
        line("M7 25 20 13 27 17", INK, 9), line("M7 25 20 13 27 17", "#ffffff", 3.5),
    ],
    "objectif": [
        c(29, 35, 24, "#ff5a5f"), c(29, 35, 15, "#ffffff"), c(29, 35, 6.5, "#ff5a5f"),
        line("M29 35 50 14", INK, 8), line("M29 35 50 14", "#ffc22e", 3), p("M47 17V8L55 3V9H61L56 17Z", "#3f98fa"),
    ],
    "objets": [
        p("M17 9H47L60 25 32 58 4 25Z", "#35d6f2"), flat("M22 27H42L32 53Z", "#8df0ff"), flat("M46 27H56L36 51Z", "#159fc4"),
        p("M5 25H59M22 25 32 55 42 25 32 10Z"),
    ],
    "chrono": [
        p("M25 4H39V12H25Z", "#ffc22e"), line("M50 14 55 19", INK, 9), c(32, 36, 23, "#ff8f3d"), c(32, 36, 15.5, "#ffffff"),
        line("M32 27V36L39 40", INK, 5),
    ],
    "vies": [
        p("M32 57C8 41 4 30 4 22 4 6 25 4 32 17 39 4 60 6 60 22 60 30 56 41 32 57Z", "#ff4d6a"),
        flat("M57.5 24C56 36 47 45 32 54.5 45 41 54 34 57.5 24Z", "#d12a4b"),
        line("M12 22C12 16 16 13 20 13.5", "#ffffff", 5),
    ],
    "victoire": [
        line("M16 15H8C7 27 13 33 21 33M48 15H56C57 27 51 33 43 33", INK, 10),
        line("M16 15H8C7 27 13 33 21 33M48 15H56C57 27 51 33 43 33", "#ffc22e", 3.5),
        p("M27 38H37V50H27Z", "#e5930f"), p("M15 7H49V22C49 34 42 41 32 41 22 41 15 34 15 22Z", "#ffc22e"),
        flat("M41 9H47V22C47 32 41 38 34 39 40 34 41 28 41 9Z", "#e5930f"), p("M17 49H47V58H17Z", "#8f6bff"),
        line("M22 14V23", "#ffffff", 4.5),
    ],
    "outil": [
        p("M38 4 10 37H27L22 60 54 25H35Z", "#ffc22e"), flat("M51 27H40L31 45 26 55Z", "#e5930f"), line("M34 14 21 30", "#fff3c4", 4),
    ],
    "materiel": [
        p("M24 45H40V54H24Z", "#9aa7c9"), p("M15 53H49V59H15Z", "#eef4ff"),
        p("M5 11Q5 7 9 7H55Q59 7 59 11V43Q59 47 55 47H9Q5 47 5 43Z", "#eef4ff"), p("M12 14H52V39H12Z", "#3f98fa"),
        flat("M14 16H34L22 37H14Z", "#7cc0ff"),
    ],
    "pub": [
        p("M17 38H28L31 56Q31 58 29 58H22Q20 58 20 56Z", "#c93478"), p("M6 22H24V42H6Q4 42 4 38V26Q4 22 6 22Z", "#ffffff"),
        p("M24 22 48 8V56L24 42Z", "#ff5fa8"), flat("M26 38 46 47V52L26 41Z", "#d93a86"),
        p("M48 25Q57 26 57 32 57 38 48 39Z", "#ffc22e"),
    ],
    "zone": [
        p("M32 60C16 42 9 34 9 25A23 22 0 0 1 55 25C55 34 48 42 32 60Z", "#ff5a5f"),
        flat("M53 26C52 33 46 41 34 54.5 42 41 49 35 47 13 52 17 53 22 53 26Z", "#d1353f"), c(32, 25, 9, "#ffffff"),
    ],
}


def svg(shapes, size):
    return (
        f'<svg xmlns="http://www.w3.org/2000/svg" width="{size}" height="{size}" viewBox="0 0 64 64" '
        f'stroke="{INK}" stroke-width="4" stroke-linejoin="round" stroke-linecap="round" fill="none">{"".join(shapes)}</svg>'
    )


def main():
    for sub in ("svg", "png"):
        os.makedirs(os.path.join(OUT, sub), exist_ok=True)
    names = list(LOGOS)
    for n in names:
        with open(os.path.join(OUT, "svg", n + ".svg"), "w", encoding="utf-8") as f:
            f.write(svg(LOGOS[n], 64))
    cols = 6
    rows = -(-len(names) // cols)
    html = f'<body style="margin:0;width:{cols * SIZE}px;line-height:0;font-size:0">' + "".join(svg(LOGOS[n], SIZE) for n in names)
    with tempfile.TemporaryDirectory(ignore_cleanup_errors=True) as tmp:
        page, shot = os.path.join(tmp, "p.html"), os.path.join(tmp, "s.png")
        with open(page, "w", encoding="utf-8") as f:
            f.write(html)
        subprocess.run(
            [CHROME, "--headless=new", "--disable-gpu", "--hide-scrollbars", "--default-background-color=00000000",
             f"--user-data-dir={tmp}/prof", f"--window-size={cols * SIZE},{rows * SIZE}", f"--screenshot={shot}",
             "file:///" + page.replace("\\", "/")],
            check=True, capture_output=True, timeout=90,
        )
        sheet = Image.open(shot).convert("RGBA")
    assert sheet.getpixel((0, 0))[3] == 0, "fond non transparent"
    for i, n in enumerate(names):
        x, y = i % cols * SIZE, i // cols * SIZE
        sheet.crop((x, y, x + SIZE, y + SIZE)).save(os.path.join(OUT, "png", n + ".png"), optimize=True)
    back = Image.new("RGBA", sheet.size, (74, 84, 124, 255))
    back.alpha_composite(sheet)
    back.convert("RGB").resize((cols * 128, rows * 128)).save(os.path.join(OUT, "sheet.png"))
    print(len(names), "logos")


if __name__ == "__main__":
    main()
