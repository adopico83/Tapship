"""Genera el icono del lanzador para el vívoactive 4S.

Uso (desde la raíz del repo):
    python watch/tools/make_launcher_icon.py            # usa docs/logo-tapship.jpg si existe
    python watch/tools/make_launcher_icon.py --size 30  # cambia el tamaño

- Con docs/logo-tapship.jpg: recorta la esfera (el círculo de latón), separa el
  metal del fondo verde azulado y lo reduce a la paleta del reloj.
- Sin el logo: dibuja un icono provisional sencillo (círculo azul con un «toque» blanco).

La pantalla MIP del 4S tiene 64 colores: cada canal R, G y B solo puede valer
0x00, 0x55, 0xAA o 0xFF. Pasamos cada píxel al color más cercano de esa paleta, sin
difuminado (dithering), para que no salgan puntos raros a tamaño tan pequeño.

30×30 es el «Icon Size» del vivoactive4s en la ficha oficial de dispositivos.
A ese tamaño el reloj entero (correa y fondo negro) queda en un borrón. Por eso
el recorte va centrado en la esfera y el latón se separa del verde antes de reducir:
si no, las líneas finas se mezclan y desaparecen.
"""
import argparse
from pathlib import Path

from PIL import Image, ImageDraw, ImageEnhance, ImageFilter

ROOT = Path(__file__).resolve().parents[2]
LOGO = ROOT / "docs" / "logo-tapship.jpg"
OUT = ROOT / "watch" / "resources" / "drawables" / "launcher_icon.png"
LEVELS = (0x00, 0x55, 0xAA, 0xFF)
BLUE, WHITE = (0x00, 0x55, 0xAA), (0xFF, 0xFF, 0xFF)
# Los dos colores del logo, ya en la paleta. El latón claro de la foto cae en
# (0xAA, 0xAA, 0x55) y es bastante más claro que el fondo: así las rayas se ven.
BRASS = (0xAA, 0xAA, 0x55)
TEAL = (0x00, 0x55, 0x55)
# Por debajo de esto, un píxel reducido cuenta como fondo y no como línea de latón.
BRASS_COVER = 80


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


def _is_brass(r: int, g: int, b: int) -> bool:
    """Latón de la foto: cálido, no el negro del fondo ni el gris de la correa."""
    return r > 90 and g > 55 and (r - b) > 28 and (g - b) > 8 and r > g * 0.75


def _dial_box(img: Image.Image) -> tuple[int, int, int, int] | None:
    """Cuadrado de la esfera: el bisel es la franja de latón más ancha."""
    w, h = img.size
    px = img.load()
    spans: list[tuple[int, int, int] | None] = []
    max_w = 0
    for y in range(h):
        left = right = None
        for x in range(w):
            if _is_brass(*px[x, y]):
                if left is None:
                    left = x
                right = x
        if left is None or right is None:
            spans.append(None)
            continue
        width = right - left
        spans.append((left, right, width))
        if width > max_w:
            max_w = width
    # Si casi no hay latón, no es esta foto: el que llama usa el recorte centrado.
    if max_w < min(w, h) * 0.25:
        return None
    acc_x = acc_y = 0.0
    n = 0
    for y, span in enumerate(spans):
        if span is not None and span[2] >= max_w - 4:
            acc_x += (span[0] + span[1]) / 2
            acc_y += y
            n += 1
    if n == 0:
        return None
    cx, cy = acc_x / n, acc_y / n
    side = int(round(max_w))
    if side > w or side > h:
        return None
    left = int(round(cx - side / 2))
    top = int(round(cy - side / 2))
    left = max(0, min(left, w - side))
    top = max(0, min(top, h - side))
    return (left, top, left + side, top + side)


def _from_dial(crop: Image.Image, size: int) -> Image.Image:
    """Separa latón y fondo, engorda un poco las líneas y reduce."""
    mask = Image.new("L", crop.size, 0)
    src = crop.load()
    dst = mask.load()
    for y in range(crop.height):
        for x in range(crop.width):
            if _is_brass(*src[x, y]):
                dst[x, y] = 255
    # Unos pocos píxeles de grosor: si no, las rayas de la brújula no llegan a 30 px.
    kernel = max(3, int(crop.width / 140) | 1)
    mask = mask.filter(ImageFilter.MaxFilter(kernel))
    cover = mask.resize((size, size), Image.Resampling.BOX)
    icon = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    circle = Image.new("L", (size, size), 0)
    ImageDraw.Draw(circle).ellipse((0, 0, size - 1, size - 1), fill=255)
    cov = cover.load()
    circ = circle.load()
    out = icon.load()
    for y in range(size):
        for x in range(size):
            if circ[x, y] == 0:
                continue
            out[x, y] = (*BRASS, 255) if cov[x, y] >= BRASS_COVER else (*TEAL, 255)
    return icon


def from_logo(size: int) -> Image.Image:
    img = Image.open(LOGO).convert("RGB")
    box = _dial_box(img)
    if box is not None:
        return _from_dial(img.crop(box), size)
    # Foto sin bisel reconocible: cuadrado centrado y más contraste.
    side = min(img.size)
    left, top = (img.width - side) // 2, (img.height - side) // 2
    img = ImageEnhance.Contrast(img.crop((left, top, left + side, top + side))).enhance(1.8)
    img = img.resize((size, size), Image.Resampling.LANCZOS).convert("RGBA")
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
    return img.resize((size, size), Image.Resampling.LANCZOS)


def main() -> None:
    parser = argparse.ArgumentParser()
    # 30×30: «Icon Size» del vivoactive4s en la ficha oficial de dispositivos.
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
