"""Proqram ikonları: VcMark işarəsi. python tools/make_icons.py"""
from pathlib import Path
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
BRASS, TILE, EDGE, LAMP, OFF = (211, 188, 134), (22, 27, 28), (70, 84, 87), (108, 203, 159), (70, 84, 87)


def icon(size: int, lamps: bool) -> Image.Image:
    k = 8
    s = size * k
    im = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.rounded_rectangle((0, 0, s - 1, s - 1), radius=s * 0.2, fill=TILE, outline=EDGE, width=max(1, s // 64))
    # 24-lük torda çəkilən işarə; kiçik ölçüdə xətt qalınlaşır.
    u = s / 24 * (0.66 if lamps else 0.76)
    ox, oy = (s - 24 * u) / 2, (s - 24 * u) / 2 + (-2.3 * u if lamps else -0.35 * u)
    w = u * (1.9 if size >= 48 else 2.5)
    at = lambda x, y: (ox + x * u, oy + y * u)

    def line(*pts):
        d.line([at(*p) for p in pts], fill=BRASS, width=round(w), joint="curve")
        for p in pts:
            x, y = at(*p)
            d.ellipse((x - w / 2, y - w / 2, x + w / 2, y + w / 2), fill=BRASS)

    line((2.5, 10), (21.5, 21), (21.5, 10), (2.5, 21), (2.5, 10))
    line((12, 15.5), (12, 6))
    d.rounded_rectangle((*at(6, 2.3), *at(18, 5.7)), radius=1.2 * u, fill=BRASS)
    if lamps:
        for i in range(4):
            x, y = s * (0.245 + i * 0.145), s * 0.765
            d.rounded_rectangle((x, y, x + s * 0.095, y + s * 0.07), radius=s * 0.016, fill=LAMP if i != 2 else OFF)
    return im.resize((size, size), Image.LANCZOS)


for lamps, path in ((False, "windows/runner/resources/valvecontrol.ico"), (True, "simulator/windows/runner/resources/app_icon.ico")):
    sizes = [256, 128, 64, 48, 40, 32, 24, 20, 16]
    frames = [icon(n, lamps) for n in sizes]
    frames[0].save(ROOT / path, format="ICO", sizes=[(n, n) for n in sizes], append_images=frames[1:])
    print(path)
