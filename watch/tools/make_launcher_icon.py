"""Genera el icono del lanzador para el vívoactive 4S.

Uso (desde la raíz del repo):
    python watch/tools/make_launcher_icon.py            # usa docs/logo-tapship.jpg si existe
    python watch/tools/make_launcher_icon.py --size 30  # cambia el tamaño

- Con docs/logo-tapship.jpg: lo recorta en cuadrado, lo reduce y lo pasa a la paleta del reloj.
- Sin el logo: dibuja un icono provisional sencillo (círculo azul con un «toque» blanco).

La pantalla MIP del 4S tiene 64 colores: cada canal R, G y B solo puede valer
0x00, 0x55, 0xAA o 0xFF. Pasamos cada píxel al color más cercano de esa paleta, sin
difuminado (dithering), para que no salgan puntos raros a tamaño tan pequeño.
"""
import argparse
from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[2]
LOGO = ROOT / "docs" / "logo-tapship.jpg"
OUT = ROOT / "watch" / "resources" / "drawables" / "launcher_icon.png"
LEVELS = (0x00, 0x55, 0xAA, 0xFF)
BLUE, WHITE = (0x00, 0x55, 0xAA), (0xFF, 0xFF, 0xFF)


def to_mip_palette(img: Image.Image, allowed: list[tuple[int, int, int]] | None = None) -> Image.Image:
    """Pasa la imagen a la paleta del reloj. Con `allowed`, solo a esos colores."""
    img = img.convert("RGBA")
    px = img.load()
    for y in range(img.height):
        for x in range(img.width):
            r, g, b, a = px[x, y]
            if a < 128:
                px[x, y] = (0, 0, 0, 0)  # transparente del todo: el reloj no mezcla
            else:
                if allowed:
                    rgb = min(allowed, key=lambda p: sum((p[i] - (r, g, b)[i]) ** 2 for i in range(3)))
                else:
                    rgb = tuple(min(LEVELS, key=lambda v: abs(v - c)) for c in (r, g, b))
                px[x, y] = (*rgb, 255)
    return img


def from_logo(size: int) -> Image.Image:
    img = Image.open(LOGO).convert("RGBA")
    side = min(img.size)
    left, top = (img.width - side) // 2, (img.height - side) // 2
    img = img.crop((left, top, left + side, top + side))
    img = img.resize((size, size), Image.LANCZOS)
    # Máscara redonda: el lanzador del 4S es redondo
    mask = Image.new("L", (size, size), 0)
    ImageDraw.Draw(mask).ellipse((0, 0, size - 1, size - 1), fill=255)
    img.putalpha(mask)
    return img


def provisional(size: int) -> Image.Image:
    s = 8  # se dibuja a 8x y se reduce, para que los bordes salgan limpios
    big = size * s
    img = Image.new("RGBA", (big, big), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.ellipse((0, 0, big - 1, big - 1), fill=(*BLUE, 255))                      # fondo azul
    c, w = big / 2, big * 0.07
    r1 = big * 0.30
    d.ellipse((c - r1, c - r1, c + r1, c + r1), outline=(255, 255, 255, 255), width=int(w))  # onda
    r0 = big * 0.13
    d.ellipse((c - r0, c - r0, c + r0, c + r0), fill=(255, 255, 255, 255))      # el toque
    return img.resize((size, size), Image.LANCZOS)


def main() -> None:
    parser = argparse.ArgumentParser()
    # Tamaño provisional: confirmar en la ficha oficial del vivoactive4s (Launcher Icon).
    # Si no coincide, el compilador avisa y lo escala.
    parser.add_argument("--size", type=int, default=30)
    args = parser.parse_args()
    if LOGO.exists():
        icon = to_mip_palette(from_logo(args.size))
    else:
        icon = to_mip_palette(provisional(args.size), allowed=[BLUE, WHITE])
    icon.save(OUT)
    print(f"{'logo' if LOGO.exists() else 'provisional'} → {OUT.relative_to(ROOT)} ({args.size}x{args.size})")


if __name__ == "__main__":
    main()
