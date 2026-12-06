"""Writes the app icon SVG sources (design 17, rule 11: no text) into res://assets/icon/.

Layers share one 512x512 drawing:
  background = night sky, moon, stars and the patchwork blanket (full bleed)
  foreground = pillow + sleepy orange cat head (hidden below the blanket edge), paws and "z" marks
Files:
  icon.svg              project / desktop icon (rounded corners, both layers)
  icon_store.svg        Play Store 512 icon (square, full bleed; the store applies its own mask)
  adaptive_bg.svg       Android adaptive background (layers scaled by ADAPTIVE_SCALE so the cat sits in
  adaptive_fg.svg       the 66 % safe zone; the background still fills the whole square)
  adaptive_mono.svg     Android 13 themed icon: white silhouette with the face cut out
Rasterise with: godot --headless --path . --script res://scripts/tools/render_icons.gd
Run: python scripts/tools/make_icon_svgs.py
"""
import os

OUT = os.path.join(os.path.dirname(__file__), "..", "..", "assets", "icon")
ADAPTIVE_SCALE = 0.74

SKY_TOP = "#45558A"
SKY_BOTTOM = "#27304F"
MOON = "#FFE6A8"
STAR = "#FFF4D6"
FUR = "#F2A65A"
FUR_DARK = "#D9853A"
EAR_IN = "#F7C1B5"
INK = "#4A3B35"
NOSE = "#E98A8A"
PILLOW = "#F6EFE4"
PILLOW_SHADE = "#E4D8C6"
PATCHES = ["#F7C873", "#F4A6A6", "#A8D5BA", "#A9C4EB", "#F4A6A6", "#F7C873"]
Z_COL = "#FFFFFF"

WAVE = "M-420 342 Q-300 318 -180 340 T60 338 Q148 316 256 336 T472 334 T712 336 T952 338 L952 960 L-420 960 Z"
ABOVE_WAVE = "M-420 -420 L952 -420 L952 338 Q832 318 712 336 T472 334 Q364 352 256 336 T60 338 T-180 340 T-420 342 Z"


def defs() -> str:
    return f"""<defs>
  <linearGradient id="sky" x1="0" y1="0" x2="0" y2="1">
    <stop offset="0" stop-color="{SKY_TOP}"/><stop offset="1" stop-color="{SKY_BOTTOM}"/>
  </linearGradient>
  <radialGradient id="glow" cx="0.5" cy="0.5" r="0.5">
    <stop offset="0" stop-color="{MOON}" stop-opacity="0.45"/><stop offset="1" stop-color="{MOON}" stop-opacity="0"/>
  </radialGradient>
  <clipPath id="above"><path d="{ABOVE_WAVE}"/></clipPath>
  <clipPath id="blanket"><path d="{WAVE}"/></clipPath>
</defs>"""


def sky() -> str:
    stars = [(300, 92, 6), (420, 70, 4), (458, 170, 5), (84, 200, 4), (210, 60, 3), (360, 200, 3)]
    s = [f'<rect x="-420" y="-420" width="1372" height="1380" fill="url(#sky)"/>',
         f'<circle cx="128" cy="118" r="92" fill="url(#glow)"/>',
         f'<mask id="crescent" maskUnits="userSpaceOnUse" x="0" y="0" width="512" height="512">'
         f'<circle cx="128" cy="118" r="48" fill="#FFFFFF"/><circle cx="152" cy="102" r="42" fill="#000000"/></mask>',
         f'<circle cx="128" cy="118" r="48" fill="{MOON}" mask="url(#crescent)"/>']
    for x, y, r in stars:
        s.append(f'<circle cx="{x}" cy="{y}" r="{r}" fill="{STAR}" opacity="0.9"/>')
    return "\n".join(s)


def blanket() -> str:
    parts = [f'<g clip-path="url(#blanket)">']
    cols = [-420, 40, 184, 328, 472, 952]
    rows = [300, 424, 960]
    i = 0
    for r in range(len(rows) - 1):
        for c in range(len(cols) - 1):
            col = PATCHES[(i + r) % len(PATCHES)]
            parts.append(f'<rect x="{cols[c]}" y="{rows[r]}" width="{cols[c + 1] - cols[c]}" '
                         f'height="{rows[r + 1] - rows[r]}" fill="{col}"/>')
            i += 1
    stitch = 'stroke="#FFFFFF" stroke-opacity="0.75" stroke-width="5" stroke-dasharray="14 10" fill="none"'
    for x in cols[1:-1]:
        parts.append(f'<line x1="{x}" y1="300" x2="{x}" y2="960" {stitch}/>')
    parts.append(f'<line x1="-420" y1="424" x2="952" y2="424" {stitch}/>')
    parts.append('</g>')
    # A soft fold line along the top edge.
    parts.append(f'<path d="M-420 346 Q-300 322 -180 344 T60 342 Q148 320 256 340 T472 338 T712 340 T952 342" '
                 f'stroke="#FFFFFF" stroke-opacity="0.55" stroke-width="8" fill="none" stroke-linecap="round"/>')
    return "\n".join(parts)


def head_shapes(fill_fur: str, fill_ear: str, fill_pillow: str, fill_shade: str, stripes: bool) -> str:
    s = [f'<ellipse cx="256" cy="352" rx="176" ry="66" fill="{fill_pillow}"/>',
         f'<ellipse cx="256" cy="372" rx="160" ry="40" fill="{fill_shade}"/>',
         f'<path d="M168 246 L176 150 Q182 140 192 148 L246 204 Z" fill="{fill_fur}"/>',
         f'<path d="M344 246 L336 150 Q330 140 320 148 L266 204 Z" fill="{fill_fur}"/>',
         f'<path d="M184 222 L188 172 L224 206 Z" fill="{fill_ear}"/>',
         f'<path d="M328 222 L324 172 L288 206 Z" fill="{fill_ear}"/>',
         f'<ellipse cx="256" cy="284" rx="104" ry="86" fill="{fill_fur}"/>']
    if stripes:
        s += [f'<path d="M256 206 L256 232 M232 210 L238 232 M280 210 L274 232" stroke="{FUR_DARK}" '
              f'stroke-width="9" stroke-linecap="round" fill="none"/>']
    return "\n".join(s)


def face(ink: str, nose: str, cheeks: bool) -> str:
    s = [f'<path d="M198 286 Q218 302 238 286" stroke="{ink}" stroke-width="9" stroke-linecap="round" fill="none"/>',
         f'<path d="M274 286 Q294 302 314 286" stroke="{ink}" stroke-width="9" stroke-linecap="round" fill="none"/>',
         f'<ellipse cx="256" cy="308" rx="11" ry="8" fill="{nose}"/>',
         f'<path d="M256 314 Q248 326 236 320 M256 314 Q264 326 276 320" stroke="{ink}" stroke-width="6" '
         f'stroke-linecap="round" fill="none"/>']
    if cheeks:
        s += [f'<ellipse cx="196" cy="318" rx="16" ry="11" fill="{NOSE}" opacity="0.45"/>',
              f'<ellipse cx="316" cy="318" rx="16" ry="11" fill="{NOSE}" opacity="0.45"/>']
    return "\n".join(s)


def paws(fill: str, toe: str) -> str:
    s = []
    for cx in (200, 312):
        s.append(f'<ellipse cx="{cx}" cy="344" rx="30" ry="20" fill="{fill}"/>')
        for dx in (-10, 0, 10):
            s.append(f'<line x1="{cx + dx}" y1="336" x2="{cx + dx}" y2="348" stroke="{toe}" stroke-width="4" '
                     f'stroke-linecap="round"/>')
    return "\n".join(s)


def zs(col: str) -> str:
    def z(x: float, y: float, w: float, sw: float) -> str:
        return (f'<path d="M{x} {y} H{x + w} L{x} {y + w} H{x + w}" stroke="{col}" stroke-width="{sw}" '
                f'stroke-linecap="round" stroke-linejoin="round" fill="none"/>')
    return "\n".join([z(350, 168, 34, 9), z(398, 118, 26, 8), z(436, 80, 18, 6)])


def foreground() -> str:
    return "\n".join([f'<g clip-path="url(#above)">', head_shapes(FUR, EAR_IN, PILLOW, PILLOW_SHADE, True),
                      face(INK, NOSE, True), '</g>', paws(FUR, FUR_DARK), zs(Z_COL)])


def svg(body: str, rounded: bool = False) -> str:
    clip = ''
    open_g, close_g = '', ''
    if rounded:
        clip = '<clipPath id="round"><rect x="0" y="0" width="512" height="512" rx="112"/></clipPath>'
        open_g, close_g = '<g clip-path="url(#round)">', '</g>'
    return (f'<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">\n'
            f'{defs()}\n<defs>{clip}</defs>\n{open_g}\n{body}\n{close_g}\n</svg>\n')


def scaled(body: str) -> str:
    s = ADAPTIVE_SCALE
    t = 256 * (1 - s)
    return f'<g transform="translate({t:.2f} {t:.2f}) scale({s})">\n{body}\n</g>'


def mono() -> str:
    # White silhouette (head, ears, paws, z marks) with the closed eyes, nose and mouth cut out.
    shapes = "\n".join([f'<g clip-path="url(#above)">', head_shapes("#FFFFFF", "#FFFFFF", "#000000", "#000000", False),
                        '</g>', paws("#FFFFFF", "#FFFFFF"), zs("#FFFFFF")])
    cut = face("#000000", "#000000", False)
    return (f'<defs><mask id="m" maskUnits="userSpaceOnUse" x="-420" y="-420" width="1372" height="1380">'
            f'<rect x="-420" y="-420" width="1372" height="1380" fill="#000000"/>\n{shapes}\n{cut}\n</mask></defs>\n'
            f'<rect x="-420" y="-420" width="1372" height="1380" fill="#FFFFFF" mask="url(#m)"/>')


def main() -> None:
    os.makedirs(OUT, exist_ok=True)
    full = "\n".join([sky(), blanket(), foreground()])
    files = {
        "icon.svg": svg(full, rounded=True),
        "icon_store.svg": svg(full),
        "adaptive_bg.svg": svg(scaled("\n".join([sky(), blanket()]))),
        "adaptive_fg.svg": svg(scaled(foreground())),
        "adaptive_mono.svg": svg(scaled(mono())),
    }
    for name, text in files.items():
        with open(os.path.join(OUT, name), "w", encoding="utf-8", newline="\n") as f:
            f.write(text)
        print("wrote", name)


if __name__ == "__main__":
    main()
