"""
Extracts, alpha-mats (with color-unmixed de-fringing), optimizes, and organizes
all artwork from C:/Users/mehme/Downloads/uykucu_kediler_gorsel_paketi into
res://assets/art/ and res://assets/icon/, plus verification contact sheets.
"""

import os
import math
import numpy as np
from PIL import Image, ImageDraw, ImageFilter
from scipy import ndimage

SRC = r"C:\Users\mehme\Downloads\uykucu_kediler_gorsel_paketi"
REPO = r"C:\Users\mehme\Documents\sleepycats"
ART = os.path.join(REPO, "assets", "art")
ICON = os.path.join(REPO, "assets", "icon")
SCRATCH = r"C:\Users\mehme\.gemini\antigravity\brain\42c420ca-280d-4ea1-a2de-8db92d0faf85\scratch\art_verify"

os.makedirs(ART, exist_ok=True)
os.makedirs(ICON, exist_ok=True)
os.makedirs(SCRATCH, exist_ok=True)


def load_rgb(rel_path: str) -> Image.Image:
    return Image.open(os.path.join(SRC, rel_path)).convert("RGB")


def save_png(im: Image.Image, out_path: str, max_dim: int = 0) -> None:
    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    if max_dim > 0:
        w, h = im.size
        if max(w, h) > max_dim:
            scale = max_dim / float(max(w, h))
            im = im.resize((max(1, int(round(w * scale))), max(1, int(round(h * scale)))), Image.LANCZOS)
    im.save(out_path, format="PNG", optimize=True)


def save_jpg(im: Image.Image, out_path: str, max_w: int = 0, quality: int = 86) -> None:
    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    im = im.convert("RGB")
    if max_w > 0 and im.size[0] > max_w:
        scale = max_w / float(im.size[0])
        im = im.resize((max_w, max(1, int(round(im.size[1] * scale)))), Image.LANCZOS)
    im.save(out_path, format="JPEG", quality=quality, optimize=True, progressive=True)


def trim_alpha(im: Image.Image, pad: int = 2, alpha_thresh: int = 8) -> Image.Image:
    arr = np.asarray(im)
    ys, xs = np.where(arr[:, :, 3] > alpha_thresh)
    if len(xs) == 0:
        return im
    h, w = arr.shape[:2]
    x0 = max(0, int(xs.min()) - pad)
    y0 = max(0, int(ys.min()) - pad)
    x1 = min(w, int(xs.max()) + 1 + pad)
    y1 = min(h, int(ys.max()) + 1 + pad)
    return im.crop((x0, y0, x1, y1))


def pad_to_square(im: Image.Image, pad_frac: float = 0.04) -> Image.Image:
    w, h = im.size
    side = int(math.ceil(max(w, h) * (1.0 + pad_frac * 2.0)))
    out = Image.new("RGBA", (side, side), (0, 0, 0, 0))
    out.paste(im, ((side - w) // 2, (side - h) // 2), im)
    return out


def remove_bg_floodfill(
    im: Image.Image,
    bg_color=None,
    tol_hard: float = 20.0,
    tol_soft: float = 52.0,
    punch_holes: bool = False,
    hole_tol: float = 16.0,
    min_hole_area: int = 28,
    erode_px: int = 0,
) -> Image.Image:
    """
    Border-connected floodfill alpha extraction with color-unmixed anti-aliased edges.
    Preserves white/cream interiors (cat fur, eyes, cards) while leaving zero halo on dark Night UI.
    """
    arr = np.asarray(im.convert("RGB"), dtype=np.float32)
    h, w, _ = arr.shape
    if bg_color is None:
        border = np.concatenate([arr[0, :], arr[-1, :], arr[:, 0], arr[:, -1]], axis=0)
        bg = np.median(border, axis=0)
    else:
        bg = np.array(bg_color, dtype=np.float32)

    dist = np.linalg.norm(arr - bg[None, None, :], axis=2)

    # 1) Border-connected soft background mask
    bg_cand = dist < tol_soft
    lbl, _ = ndimage.label(bg_cand)
    border_labels = set(np.unique(np.concatenate([lbl[0, :], lbl[-1, :], lbl[:, 0], lbl[:, -1]])))
    border_labels.discard(0)
    ext_bg = np.isin(lbl, list(border_labels))

    if punch_holes:
        # Also remove enclosed background holes that closely match bg_color
        hole_cand = (dist < hole_tol) & (~ext_bg)
        hlbl, hn = ndimage.label(hole_cand)
        if hn > 0:
            counts = np.bincount(hlbl.ravel())
            big_holes = np.where(counts >= min_hole_area)[0]
            big_holes = big_holes[big_holes != 0]
            if len(big_holes) > 0:
                ext_bg = ext_bg | np.isin(hlbl, big_holes)

    if erode_px > 0:
        ext_bg = ndimage.binary_dilation(ext_bg, iterations=erode_px)

    # 2) Compute smooth alpha only along background + 2px transition band next to ext_bg
    alpha = np.ones((h, w), dtype=np.float32)
    # Pixels solidly in ext_bg and below tol_hard -> fully transparent
    alpha[ext_bg & (dist <= tol_hard)] = 0.0
    # Pixels in ext_bg between tol_hard and tol_soft -> smooth ramp
    mid = ext_bg & (dist > tol_hard) & (dist < tol_soft)
    alpha[mid] = np.clip((dist[mid] - tol_hard) / max(tol_soft - tol_hard, 1.0), 0.0, 1.0)

    # 1px fringe right outside ext_bg: softly unmix if close to bg
    fringe = ndimage.binary_dilation(ext_bg, iterations=1) & (~ext_bg)
    fringe_close = fringe & (dist < tol_soft * 1.15)
    alpha[fringe_close] = np.minimum(
        alpha[fringe_close],
        np.clip((dist[fringe_close] - tol_hard * 0.7) / max(tol_soft - tol_hard * 0.7, 1.0), 0.0, 1.0),
    )

    # 3) Color unmixing on semi-transparent edge pixels to remove cream/navy halo completely
    out_rgb = arr.copy()
    semi = (alpha > 0.01) & (alpha < 0.99)
    a_safe = np.maximum(alpha[semi], 0.14)[:, None]
    out_rgb[semi] = np.clip((arr[semi] - (1.0 - alpha[semi][:, None]) * bg[None, :]) / a_safe, 0.0, 255.0)
    out_rgb[alpha <= 0.01] = 0.0

    rgba = np.dstack([out_rgb, alpha * 255.0]).astype(np.uint8)
    return Image.fromarray(rgba, mode="RGBA")


def remove_dark_glow(im: Image.Image, bg_color=(40, 36, 64), lo: float = 12.0, hi: float = 155.0, gamma: float = 0.85) -> Image.Image:
    """Converts glowing light sprites on dark navy background into smooth transparent RGBA."""
    arr = np.asarray(im.convert("RGB"), dtype=np.float32)
    bg = np.array(bg_color, dtype=np.float32)
    diff = np.maximum(arr - bg[None, None, :], 0.0)
    strength = np.max(diff, axis=2)
    alpha = np.clip((strength - lo) / max(hi - lo, 1.0), 0.0, 1.0) ** gamma
    # Also gently kill outer edge box if faint glow touches border
    a_safe = np.maximum(alpha, 0.08)[:, :, None]
    rgb = np.clip((arr - (1.0 - alpha[:, :, None]) * bg[None, None, :]) / a_safe, 0.0, 255.0)
    rgb[alpha <= 0.01] = 0.0
    rgba = np.dstack([rgb, alpha * 255.0]).astype(np.uint8)
    return Image.fromarray(rgba, mode="RGBA")


def extract_box(
    sheet: Image.Image,
    box,
    bg_color=None,
    tol_hard: float = 20.0,
    tol_soft: float = 50.0,
    punch_holes: bool = False,
    hole_tol: float = 16.0,
    trim: bool = True,
    square: bool = False,
    pad: int = 2,
) -> Image.Image:
    crop = sheet.crop(box)
    res = remove_bg_floodfill(
        crop, bg_color=bg_color, tol_hard=tol_hard, tol_soft=tol_soft,
        punch_holes=punch_holes, hole_tol=hole_tol
    )
    if trim:
        res = trim_alpha(res, pad=pad)
    if square:
        res = pad_to_square(res)
    return res


def make_contact_sheet(paths_and_labels, out_path: str, thumb: int = 120, cols: int = 6) -> None:
    if not paths_and_labels:
        return
    rows = int(math.ceil(len(paths_and_labels) / float(cols)))
    cell_w = thumb + 16
    cell_h = thumb + 28
    canvas = Image.new("RGB", (cols * cell_w, rows * cell_h), (255, 246, 236))
    draw = ImageDraw.Draw(canvas)
    for idx, (p, label) in enumerate(paths_and_labels):
        r = idx // cols
        c = idx % cols
        x0 = c * cell_w
        y0 = r * cell_h
        # Split background: left half Day cream (#FFF6EC), right half Night navy (#2B2440)
        draw.rectangle([x0 + 2, y0 + 2, x0 + cell_w // 2, y0 + thumb + 8], fill=(255, 246, 236))
        draw.rectangle([x0 + cell_w // 2, y0 + 2, x0 + cell_w - 2, y0 + thumb + 8], fill=(43, 36, 64))
        draw.rectangle([x0 + 2, y0 + 2, x0 + cell_w - 2, y0 + thumb + 8], outline=(180, 165, 150))
        if os.path.exists(p):
            im = Image.open(p).convert("RGBA")
            im.thumbnail((thumb - 6, thumb - 6), Image.LANCZOS)
            px = x0 + (cell_w - im.width) // 2
            py = y0 + 5 + (thumb - im.height) // 2
            canvas.paste(im, (px, py), im)
        draw.text((x0 + 6, y0 + thumb + 10), label[:18], fill=(74, 59, 50))
    canvas.save(out_path, format="PNG")


# ==============================================================================
# 1. APP ICONS, SPLASH, LOGOS & STORE GRAPHIC
# ==============================================================================
def build_icons_and_logos():
    print("[1/11] Building icons, splash, logos...")
    sq = load_rgb("01_ikon_logo_ve_giris_ekranlari/app_icon_main_square.jpg")
    for sz in (192, 256, 512, 1024):
        save_png(sq.resize((sz, sz), Image.LANCZOS), os.path.join(ICON, f"icon_{sz}.png"))

    # Adaptive Background (432x432): full-bleed night sky + crescent moon & stars
    # Copy top 480px (sky + moon/stars) and softly fill bottom half with dark sky gradient
    bg_arr = np.asarray(sq, dtype=np.float32)
    sky_grad = np.zeros((1024, 1024, 3), dtype=np.float32)
    top_col = bg_arr[10, 512]
    mid_col = bg_arr[420, 120]
    bot_col = mid_col * 0.92
    for y in range(1024):
        t = y / 1023.0
        sky_grad[y, :] = top_col * (1.0 - t) + bot_col * t
    # Keep moon & stars from upper-right quadrant ONLY (well clear of cat's right ear at x<695, y>260!)
    moon_src = bg_arr[0:290, 710:1024]
    moon_dist = np.linalg.norm(moon_src - sky_grad[0:290, 710:1024], axis=2)
    m_alpha = np.clip((moon_dist - 16.0) / 45.0, 0.0, 1.0)[:, :, None]
    sky_grad[0:290, 710:1024] = sky_grad[0:290, 710:1024] * (1.0 - m_alpha) + moon_src * m_alpha
    adaptive_bg = Image.fromarray(np.clip(sky_grad, 0, 255).astype(np.uint8), "RGB").resize((432, 432), Image.LANCZOS)
    save_png(adaptive_bg, os.path.join(ICON, "adaptive_bg_432.png"))

    # Adaptive Foreground (432x432): transparent outside cat + patchwork blanket + Zzz, inside 288x288 safe zone
    fg_arr = np.asarray(sq, dtype=np.float32)
    fg_clean = fg_arr.copy()
    # Erase moon & stars in upper-right corner (x >= 710, y < 290) without touching cat ear!
    fg_clean[0:290, 710:1024] = sky_grad[0:290, 710:1024]
    # Also erase small scattered stars on upper-right edge (x >= 720, y 290..350)
    star_patch = fg_clean[290:360, 735:1024]
    fg_clean[290:360, 735:1024] = sky_grad[290:360, 735:1024]
    sky_dist = np.linalg.norm(fg_clean - sky_grad, axis=2)
    sky_cand = sky_dist < 42.0
    lbl, _ = ndimage.label(sky_cand)
    top_labels = set(np.unique(lbl[0, :]))
    top_labels.discard(0)
    is_sky = np.isin(lbl, list(top_labels))
    alpha = np.ones((1024, 1024), dtype=np.float32)
    alpha[is_sky & (sky_dist < 22.0)] = 0.0
    mid = is_sky & (sky_dist >= 22.0) & (sky_dist < 42.0)
    alpha[mid] = np.clip((sky_dist[mid] - 22.0) / 20.0, 0.0, 1.0)
    # Softly fade bottom edge of patchwork blanket into a cozy rounded safe-zone mask
    fg_rgba = np.dstack([fg_clean, alpha * 255.0]).astype(np.uint8)
    fg_im = Image.fromarray(fg_rgba, "RGBA")
    # Crop around cat + blanket + Zzz and place comfortably centered in 432x432 (288 safe zone)
    # Use circular soft clip at radius 172px around center so Android adaptive circle/squircle masks look crisp
    fg_scaled = fg_im.resize((308, 308), Image.LANCZOS)
    fg_canvas = Image.new("RGBA", (432, 432), (0, 0, 0, 0))
    fg_canvas.paste(fg_scaled, (62, 74), fg_scaled)
    # Apply gentle circular mask at r=168 so bottom corners don't poke awkwardly
    yy, xx = np.ogrid[:432, :432]
    rr = np.sqrt((xx - 216.0) ** 2 + (yy - 216.0) ** 2)
    cmask = np.clip((174.0 - rr) / 14.0, 0.0, 1.0)
    fg_c_arr = np.asarray(fg_canvas, dtype=np.float32)
    fg_c_arr[:, :, 3] *= cmask
    save_png(Image.fromarray(fg_c_arr.astype(np.uint8), "RGBA"), os.path.join(ICON, "adaptive_fg_432.png"))

    # Adaptive Monochrome (432x432): white silhouette on transparent background
    mono_src = load_rgb("01_ikon_logo_ve_giris_ekranlari/app_icon_android_monochrome.jpg")
    m_arr = np.asarray(mono_src, dtype=np.float32)
    lum = 0.299 * m_arr[:, :, 0] + 0.587 * m_arr[:, :, 1] + 0.114 * m_arr[:, :, 2]
    m_alpha = np.clip((238.0 - lum) / 120.0, 0.0, 1.0)
    mono_rgba = np.zeros((1024, 1024, 4), dtype=np.uint8)
    mono_rgba[:, :, 0:3] = 255
    mono_rgba[:, :, 3] = (m_alpha * 255.0).astype(np.uint8)
    mono_im = trim_alpha(Image.fromarray(mono_rgba, "RGBA"), pad=4)
    mono_im.thumbnail((270, 270), Image.LANCZOS)
    mono_out = Image.new("RGBA", (432, 432), (0, 0, 0, 0))
    mono_out.paste(mono_im, ((432 - mono_im.width) // 2, (432 - mono_im.height) // 2), mono_im)
    save_png(mono_out, os.path.join(ICON, "adaptive_mono_432.png"))

    # Boot Splash (720x1280): bilingual textless cozy cream (#FFF6EC) with fairy lights + sleeping cats + moon
    ls = load_rgb("01_ikon_logo_ve_giris_ekranlari/loading_screen_tr.jpg")  # 768x1376
    splash = Image.new("RGB", (720, 1280), (255, 246, 236))
    # Top fairy lights strip (y 0..145)
    lights = extract_box(ls, (0, 0, 768, 150), tol_hard=14, tol_soft=36, trim=False)
    lights = lights.resize((720, int(round(150 * 720 / 768.0))), Image.LANCZOS)
    splash.paste(lights, (0, 0), lights)
    # Center sleeping tabby + Pamuk + moon + Zzz (y 450..1085)
    cats_hero = extract_box(ls, (20, 455, 748, 1095), tol_hard=14, tol_soft=38, trim=True)
    cats_hero.thumbnail((640, 640), Image.LANCZOS)
    splash.paste(cats_hero, ((720 - cats_hero.width) // 2, (1280 - cats_hero.height) // 2 - 20), cats_hero)
    save_png(splash, os.path.join(ICON, "splash.png"))

    # Logos TR and EN (transparent PNGs — both Day dark-brown AND Night light-cream variants!)
    logos = load_rgb("01_ikon_logo_ve_giris_ekranlari/game_logos_tr_en.jpg")
    logo_tr = extract_box(logos, (80, 110, 1190, 395), tol_hard=16, tol_soft=44, punch_holes=True, hole_tol=18, trim=True)
    logo_en = extract_box(logos, (140, 455, 1130, 745), tol_hard=16, tol_soft=44, punch_holes=True, hole_tol=18, trim=True)
    save_png(logo_tr, os.path.join(ART, "logos", "logo_tr.png"), max_dim=720)
    save_png(logo_en, os.path.join(ART, "logos", "logo_en.png"), max_dim=720)

    def make_night_logo(day_im: Image.Image) -> Image.Image:
        arr = np.asarray(day_im.convert("RGBA"), dtype=np.float32).copy()
        # Keep warm golden crescent moon pixels (high R & G, lower B), convert dark brown ink -> soft cream #F4E9DA
        r, g, b, a = arr[:, :, 0], arr[:, :, 1], arr[:, :, 2], arr[:, :, 3]
        is_moon = (r > 195) & (g > 155) & (r - b > 35)
        not_moon = (~is_moon) & (a > 5)
        # Preserve inner glossy white highlights while lifting dark brown lettering cleanly to cream
        lum = (0.299 * r + 0.587 * g + 0.114 * b) / 255.0
        # Map dark brown (lum ~0.22) -> #F4E9DA (244, 233, 218), bright highlight (lum ~0.95) -> #FFFDF8
        t = np.clip((lum - 0.18) / 0.72, 0.0, 1.0)
        arr[not_moon, 0] = 244.0 + t[not_moon] * 11.0
        arr[not_moon, 1] = 233.0 + t[not_moon] * 18.0
        arr[not_moon, 2] = 218.0 + t[not_moon] * 26.0
        return Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8), "RGBA")

    save_png(make_night_logo(logo_tr), os.path.join(ART, "logos", "logo_tr_night.png"), max_dim=720)
    save_png(make_night_logo(logo_en), os.path.join(ART, "logos", "logo_en_night.png"), max_dim=720)

    # Google Play feature graphic (1024x500) -> docs/store_feature_graphic.png (kept out of APK!)
    feat = load_rgb("08_diger_ekranlar_ve_magaza/store_google_play_feature_graphic.jpg")
    # Center-crop to 1024:500 aspect (2.048) then resize
    fw, fh = feat.size
    target_ratio = 1024.0 / 500.0
    cur_ratio = fw / float(fh)
    if cur_ratio > target_ratio:
        new_w = int(round(fh * target_ratio))
        x0 = (fw - new_w) // 2
        feat_c = feat.crop((x0, 0, x0 + new_w, fh))
    else:
        new_h = int(round(fw / target_ratio))
        y0 = (fh - new_h) // 2
        feat_c = feat.crop((0, y0, fw, y0 + new_h))
    save_png(feat_c.resize((1024, 500), Image.LANCZOS), os.path.join(REPO, "docs", "store_feature_graphic.png"))

    return [
        (os.path.join(ICON, "icon_512.png"), "icon_512"),
        (os.path.join(ICON, "adaptive_bg_432.png"), "adaptive_bg"),
        (os.path.join(ICON, "adaptive_fg_432.png"), "adaptive_fg"),
        (os.path.join(ICON, "adaptive_mono_432.png"), "adaptive_mono"),
        (os.path.join(ICON, "splash.png"), "splash"),
        (os.path.join(ART, "logos", "logo_tr.png"), "logo_tr"),
        (os.path.join(ART, "logos", "logo_tr_night.png"), "logo_tr_night"),
        (os.path.join(ART, "logos", "logo_en.png"), "logo_en"),
        (os.path.join(ART, "logos", "logo_en_night.png"), "logo_en_night"),
    ]


# ==============================================================================
# 2. 9 ROOMS (DAY & NIGHT) + 9 FLOOR TEXTURES + GOODNIGHT SCENE
# ==============================================================================
def build_rooms_and_floors():
    print("[2/11] Building 18 rooms, 9 floors, and goodnight scene...")
    room_names = [
        ("01", "room_01_living_room"),
        ("02", "room_02_kitchen"),
        ("03", "room_03_library"),
        ("04", "room_04_garden"),
        ("05", "room_05_attic"),
        ("06", "room_06_winter_cabin"),
        ("07", "room_07_beach_house"),
        ("08", "room_08_istanbul_balcony"),
        ("09", "room_09_kyoto_house"),
    ]
    thumbs = []
    for num, base in room_names:
        for tod in ("day", "night"):
            im = load_rgb(f"05_odalar_gunduz_ve_gece/{base}_{tod}.jpg")
            out = os.path.join(ART, "rooms", f"room_{num}_{tod}.jpg")
            save_jpg(im, out, max_w=960, quality=86)
            if tod == "day" or num in ("01", "08"):
                thumbs.append((out, f"room_{num}_{tod}"))

    # 9 Floor tiles: crop cleanly INSIDE the dark-brown rounded frame (+14px inset) so seamless tiling has no border!
    fl_sheet = load_rgb("02_oyun_ekrani_ve_temel_parcalar/board_floor_textures_9_rooms.jpg")
    fl_boxes = [
        (37, 38, 343, 338), (359, 38, 665, 338), (681, 38, 988, 338),
        (37, 360, 343, 665), (359, 360, 665, 665), (681, 360, 987, 665),
        (37, 687, 343, 989), (359, 687, 665, 989), (681, 687, 987, 989),
    ]
    for i, (x0, y0, x1, y1) in enumerate(fl_boxes):
        inset = 18
        tile = fl_sheet.crop((x0 + inset, y0 + inset, x1 - inset, y1 - inset)).resize((256, 256), Image.LANCZOS)
        out = os.path.join(ART, "floors", f"floor_{i + 1:02d}.png")
        save_png(tile, out)
        thumbs.append((out, f"floor_{i + 1:02d}"))

    # Bedtime Goodnight breathing background
    gn = load_rgb("08_diger_ekranlar_ve_magaza/bedtime_goodnight_breathing_scene.jpg")
    gn_out = os.path.join(ART, "screens", "good_night_bg.jpg")
    save_jpg(gn, gn_out, max_w=720, quality=88)
    thumbs.append((gn_out, "good_night_bg"))
    return thumbs


# ==============================================================================
# 3. BLANKETS (6 COLORS + STATES + POOF CLOUDS)
# ==============================================================================
def build_blankets():
    print("[3/11] Building blankets and poof clouds...")
    sh = load_rgb("02_oyun_ekrani_ve_temel_parcalar/blankets_6_colors_patterns_and_states.jpg")
    items = [
        ("blanket_0", (60, 58, 406, 288), False),   # peach stripes
        ("blanket_1", (460, 58, 805, 288), False),  # mint polka
        ("blanket_2", (860, 58, 1206, 288), False), # lavender gingham
        ("blanket_3", (60, 322, 406, 552), False),  # sky diagonal
        ("blanket_4", (460, 322, 805, 552), False), # butter hearts
        ("blanket_5", (860, 322, 1206, 552), False),# rose waves
        ("blanket_mystery", (54, 590, 326, 798), False),
        ("blanket_error", (332, 590, 602, 798), False),
        ("blanket_hint", (608, 592, 858, 786), True),  # hollow dashed outline!
        ("poof_1", (870, 598, 1052, 786), False),
        ("poof_2", (1046, 642, 1160, 758), False),
        ("poof_3", (1158, 666, 1226, 734), False),
    ]
    thumbs = []
    for name, box, punch in items:
        im = extract_box(sh, box, tol_hard=16, tol_soft=44, punch_holes=punch, hole_tol=26, trim=True, pad=2)
        out = os.path.join(ART, "blankets", f"{name}.png")
        save_png(im, out, max_dim=320)
        thumbs.append((out, name))
    return thumbs


# ==============================================================================
# 4. BOARD BADGES, LOUPE, SLEEP BAR, GHOST PAW & VFX PARTICLES
# ==============================================================================
def build_board_and_vfx():
    print("[4/11] Building board badges, loupe, sleep bar, ghost paw, VFX...")
    sh = load_rgb("02_oyun_ekrani_ve_temel_parcalar/badges_loupe_sleep_bar_ghost_paw.jpg")
    thumbs = []

    simple_items = [
        ("badge_cream", (50, 44, 270, 272), False, 144),
        ("badge_green", (272, 44, 492, 272), False, 144),
        ("badge_orange", (492, 44, 712, 272), False, 144),
        ("badge_mystery", (712, 44, 934, 272), False, 144),
        ("special_box", (958, 112, 1046, 205), False, 96),
        ("special_long", (1042, 112, 1130, 205), False, 96),
        ("special_mystery", (1124, 112, 1214, 205), False, 96),
        ("sleep_track", (50, 292, 450, 408), False, 320),
        ("sleep_fill", (50, 404, 450, 520), False, 320),
    ]
    for name, box, punch, mdim in simple_items:
        im = extract_box(sh, box, tol_hard=16, tol_soft=44, punch_holes=punch, trim=True, pad=2)
        out = os.path.join(ART, "board", f"{name}.png")
        save_png(im, out, max_dim=mdim)
        thumbs.append((out, name))

    # Ghost Paw hands (open bottom wrist — close bottom silhouette with a temporary dark barrier so
    # floodfill stays OUTSIDE the hand and preserves the warm white-cream palm 100% opaque!)
    def extract_open_hand(sheet: Image.Image, box, tol_hard=14.0, tol_soft=36.0) -> Image.Image:
        crop = sheet.crop(box).convert("RGB")
        arr = np.asarray(crop, dtype=np.float32)
        h, w, _ = arr.shape
        border = np.concatenate([arr[0, :], arr[:, 0], arr[:, -1]], axis=0)
        bg = np.median(border, axis=0)
        # Find dark brown outline pixels near the bottom 25% to locate the left & right wrist endpoints
        dark = (arr[:, :, 0] < 135) & (arr[:, :, 1] < 115) & (arr[:, :, 2] < 100)
        # Build barrier copy: connect leftmost and rightmost wrist outline pixels along bottom edge
        # so floodfill from image border cannot enter the open wrist!
        work = arr.copy()
        ys_bot, xs_bot = np.where(dark[int(h * 0.65):, :])
        if len(xs_bot) >= 2:
            ys_bot = ys_bot + int(h * 0.65)
            # Find left wrist tip (min x in bottom band) and right wrist tip (max x in bottom band)
            li = int(np.argmin(xs_bot))
            ri = int(np.argmax(xs_bot))
            p0 = (int(xs_bot[li]), int(ys_bot[li]))
            p1 = (int(xs_bot[ri]), int(ys_bot[ri]))
            tmp_im = Image.fromarray(work.astype(np.uint8), "RGB")
            ImageDraw.Draw(tmp_im).line([p0, p1], fill=(74, 59, 50), width=6)
            work = np.asarray(tmp_im, dtype=np.float32)
        dist = np.linalg.norm(work - bg[None, None, :], axis=2)
        bg_cand = dist < tol_soft
        lbl, _ = ndimage.label(bg_cand)
        b_lbls = set(np.unique(np.concatenate([lbl[0, :], lbl[-1, :], lbl[:, 0], lbl[:, -1]])))
        b_lbls.discard(0)
        ext_bg = np.isin(lbl, list(b_lbls))
        # Compute alpha using original arr distances
        orig_dist = np.linalg.norm(arr - bg[None, None, :], axis=2)
        alpha = np.ones((h, w), dtype=np.float32)
        alpha[ext_bg & (orig_dist <= tol_hard)] = 0.0
        mid = ext_bg & (orig_dist > tol_hard) & (orig_dist < tol_soft)
        alpha[mid] = np.clip((orig_dist[mid] - tol_hard) / max(tol_soft - tol_hard, 1.0), 0.0, 1.0)
        # Softly fade bottom 18px of wrist so open wrist blends smoothly on any board color!
        if len(xs_bot) >= 2:
            y_wrist = max(p0[1], p1[1])
            yy = np.arange(h, dtype=np.float32)[:, None]
            wrist_fade = np.clip((y_wrist + 2.0 - yy) / 20.0, 0.0, 1.0)
            alpha = alpha * np.where(yy > y_wrist - 18.0, wrist_fade, 1.0)
        out_rgb = arr.copy()
        semi = (alpha > 0.01) & (alpha < 0.99)
        a_safe = np.maximum(alpha[semi], 0.14)[:, None]
        out_rgb[semi] = np.clip((arr[semi] - (1.0 - alpha[semi][:, None]) * bg[None, :]) / a_safe, 0.0, 255.0)
        out_rgb[alpha <= 0.01] = 0.0
        return trim_alpha(Image.fromarray(np.dstack([out_rgb, alpha * 255.0]).astype(np.uint8), "RGBA"), pad=2)

    for gname, gbox in [
        ("ghost_tap", (114, 546, 364, 806)),
        ("ghost_press", (510, 546, 764, 806)),
        ("ghost_drag", (918, 548, 1156, 806)),
    ]:
        im = extract_open_hand(sh, gbox)
        out = os.path.join(ART, "board", f"{gname}.png")
        save_png(im, out, max_dim=220)
        thumbs.append((out, gname))

    # Loupe frame: extract outer cream frame + handle, and punch transparent circular glass lens center!
    loupe = extract_box(sh, (490, 280, 756, 538), tol_hard=16, tol_soft=44, punch_holes=False, trim=True, pad=2)
    l_arr = np.asarray(loupe, dtype=np.float32)
    lh, lw = l_arr.shape[:2]
    # Center of circular ring is roughly at (lw*0.415, lh*0.425), inner radius ~lw*0.295
    # Better: find dark inner rim using inner bright glass floodfill from approximate lens center
    cx, cy = int(lw * 0.415), int(lh * 0.425)
    # Lens interior pixels are bright & low-saturation (not brown outline)
    is_brown = (l_arr[:, :, 0] < 130) & (l_arr[:, :, 1] < 110) & (l_arr[:, :, 2] < 100)
    non_brown = ~is_brown
    llbl, _ = ndimage.label(non_brown)
    center_lbl = llbl[cy, cx]
    if center_lbl != 0:
        lens_mask = (llbl == center_lbl)
        # Keep just a faint 10% warm glass tint so magnified board shines crisply underneath!
        l_arr[lens_mask, 3] = 22.0
    loupe = Image.fromarray(l_arr.astype(np.uint8), "RGBA")
    save_png(loupe, os.path.join(ART, "board", "loupe.png"), max_dim=260)
    thumbs.append((os.path.join(ART, "board", "loupe.png"), "loupe"))

    # Use spotless curled sleeping tabby for sleep_cat (zero bar-line artifacts!)
    tabby_sh = load_rgb("04_kediler_ve_ozel_turler/cat_tabby_6_states.jpg")
    sleep_cat = extract_box(tabby_sh, (838, 510, 1220, 808), tol_hard=16, tol_soft=44, trim=True, pad=2)
    save_png(sleep_cat, os.path.join(ART, "board", "sleep_cat.png"), max_dim=128)
    thumbs.append((os.path.join(ART, "board", "sleep_cat.png"), "sleep_cat"))

    # VFX particles, golden guest halo, gold star, 3 fish (dark navy bg [40, 36, 64])
    vfx = load_rgb("02_oyun_ekrani_ve_temel_parcalar/vfx_particles_golden_guest_fish.jpg")
    navy = (40, 36, 64)
    glow_items = [
        ("star_glow_1", (222, 62, 396, 232), 128),
        ("star_glow_2", (218, 240, 400, 414), 128),
        ("sparkle", (148, 164, 244, 256), 96),
        ("zzz_1", (416, 54, 606, 190), 160),
        ("zzz_2", (414, 174, 600, 290), 160),
        ("lamp_halo", (732, 20, 1175, 458), 256),
        ("golden_ring", (42, 476, 364, 800), 256),
    ]
    for name, box, mdim in glow_items:
        im = remove_dark_glow(vfx.crop(box), bg_color=navy, lo=14, hi=145, gamma=0.82)
        if name in ("zzz_1", "zzz_2"):
            # Keep top 3 largest components (the 3 Z letters) and discard any clipped swirl piece!
            zarr = np.asarray(im, dtype=np.uint8).copy()
            zlbl, zn = ndimage.label(zarr[:, :, 3] > 28)
            if zn > 3:
                counts = np.bincount(zlbl.ravel())
                counts[0] = 0
                keep = set(np.argsort(counts)[-3:].tolist())
                zarr[~np.isin(zlbl, list(keep)), 3] = 0
                im = Image.fromarray(zarr, "RGBA")
        im = trim_alpha(im, pad=3)
        out = os.path.join(ART, "vfx", f"{name}.png")
        save_png(im, out, max_dim=mdim)
        thumbs.append((out, name))

    # Solid outlined items on dark navy bg: gold_star and 3 fish sizes!
    solid_vfx = [
        ("gold_star", (376, 510, 634, 762), 180),
        ("fish_sm", (784, 494, 922, 610), 112),
        ("fish_md", (726, 606, 936, 780), 144),
        ("fish_lg", (942, 548, 1222, 782), 180),
    ]
    for name, box, mdim in solid_vfx:
        im = extract_box(vfx, box, bg_color=navy, tol_hard=18, tol_soft=46, punch_holes=False, trim=True, pad=2)
        out = os.path.join(ART, "vfx", f"{name}.png")
        save_png(im, out, max_dim=mdim)
        thumbs.append((out, name))

    # Pamuk Medallion from level_complete_result_card.jpg (exact circular mask centered at 449, 396, r=204)
    lc = load_rgb("02_oyun_ekrani_ve_temel_parcalar/level_complete_result_card.jpg")
    mx, my, mr = 449, 396, 208
    med_crop = lc.crop((mx - mr, my - mr, mx + mr, my + mr)).convert("RGBA")
    m_arr = np.asarray(med_crop, dtype=np.float32)
    yy, xx = np.ogrid[: 2 * mr, : 2 * mr]
    rr = np.sqrt((xx - mr) ** 2 + (yy - mr) ** 2)
    m_arr[:, :, 3] = np.clip((mr - 2.0 - rr) / 2.5, 0.0, 1.0) * 255.0
    med = Image.fromarray(m_arr.astype(np.uint8), "RGBA")
    save_png(med, os.path.join(ART, "vfx", "medallion_pamuk.png"), max_dim=280)
    thumbs.append((os.path.join(ART, "vfx", "medallion_pamuk.png"), "medallion_pamuk"))
    return thumbs


# ==============================================================================
# 5. TABBY 6 STATES, PAMUK 4+1 POSES, SPECIAL CAT POSES, 4 INTRO CARDS
# ==============================================================================
def build_cats_gameplay():
    print("[5/11] Building Tabby 6 states, Pamuk poses, special cats, intro cards...")
    thumbs = []

    tabby = load_rgb("04_kediler_ve_ozel_turler/cat_tabby_6_states.jpg")
    t_boxes = [
        ("waiting", (50, 50, 410, 434)),
        ("looking", (465, 45, 810, 434)),
        ("uneasy", (822, 102, 1232, 434)),
        ("uncertain", (62, 438, 364, 818)),
        ("wrong_shape", (460, 458, 800, 814)),
        ("sleeping", (838, 510, 1220, 808)),
    ]
    for name, box in t_boxes:
        im = extract_box(tabby, box, tol_hard=16, tol_soft=44, trim=True, pad=3)
        out = os.path.join(ART, "cats", "tabby", f"{name}.png")
        save_png(im, out, max_dim=256)
        thumbs.append((out, f"tabby_{name}"))

    pamuk = load_rgb("04_kediler_ve_ozel_turler/cat_pamuk_guide_poses.jpg")
    p_boxes = [
        ("idle", (30, 74, 462, 498)),
        ("walk", (468, 68, 970, 500)),
        ("yawn", (28, 548, 482, 988)),
        ("talk", (580, 578, 1002, 992)),
    ]
    for name, box in p_boxes:
        im = extract_box(pamuk, box, tol_hard=16, tol_soft=42, trim=False)
        if name == "talk":
            # Keep Pamuk intact; only clear the speech-bubble outline in upper-right (y < 102, x > 246)
            tarr = np.asarray(im, dtype=np.uint8).copy()
            tarr[:102, 246:, 3] = 0
            tarr[:20, 175:, 3] = 0
            tlbl, tn = ndimage.label(tarr[:, :, 3] > 20)
            if tn > 1:
                counts = np.bincount(tlbl.ravel())
                counts[0] = 0
                tarr[tlbl != int(np.argmax(counts)), 3] = 0
            im = Image.fromarray(tarr, "RGBA")
        im = trim_alpha(im, pad=3)
        out = os.path.join(ART, "cats", "pamuk", f"{name}.png")
        save_png(im, out, max_dim=280)
        thumbs.append((out, f"pamuk_{name}"))

    # Sad Pamuk from extras
    ext = load_rgb("08_diger_ekranlar_ve_magaza/extras_sad_pamuk_chest_door_album_polaroid.jpg")
    sad = extract_box(ext, (22, 64, 366, 404), tol_hard=16, tol_soft=42, trim=True, pad=3)
    save_png(sad, os.path.join(ART, "cats", "pamuk", "sad.png"), max_dim=280)
    thumbs.append((os.path.join(ART, "cats", "pamuk", "sad.png"), "pamuk_sad"))

    # Special cat board poses
    spec = load_rgb("04_kediler_ve_ozel_turler/cats_special_types_poses.jpg")
    s_boxes = [
        ("mystery_awake", (130, 28, 422, 320)),
        ("mystery_sleep", (458, 46, 806, 304)),
        ("box_awake", (80, 304, 430, 608)),
        ("box_sleep", (462, 324, 840, 606)),
        ("long_h", (82, 602, 850, 822)),
        ("long_v", (906, 302, 1168, 828)),
    ]
    for name, box in s_boxes:
        im = extract_box(spec, box, tol_hard=16, tol_soft=44, trim=True, pad=3)
        out = os.path.join(ART, "cats", "special", f"{name}.png")
        save_png(im, out, max_dim=360 if name.startswith("long") else 256)
        thumbs.append((out, name))

    # 4 Special Type Intro Cards
    intro = load_rgb("04_kediler_ve_ozel_turler/cats_special_types_intro_cards.jpg")
    i_boxes = [
        ("intro_obstacle", (45, 45, 500, 495)),
        ("intro_mystery", (525, 45, 985, 495)),
        ("intro_box", (35, 515, 512, 975)),
        ("intro_long", (505, 515, 1015, 975)),
    ]
    for name, box in i_boxes:
        im = extract_box(intro, box, tol_hard=14, tol_soft=36, trim=True, pad=4)
        out = os.path.join(ART, "cats", "intro", f"{name}.png")
        save_png(im, out, max_dim=320)
        thumbs.append((out, name))
    return thumbs


# ==============================================================================
# 6. ALL 40 ALBUM CAT PORTRAITS + ALBUM STATE CARDS & HEARTS
# ==============================================================================
def build_album_cats():
    print("[6/11] Building all 40 album cat portraits + states/hearts...")
    thumbs = []
    grid_3x3 = [
        (38, 28, 351, 343), (356, 28, 669, 343), (673, 28, 986, 343),
        (38, 347, 351, 666), (356, 347, 669, 666), (673, 347, 986, 666),
        (38, 672, 351, 994), (356, 672, 669, 994), (673, 672, 986, 994),
    ]
    sheets = [
        ("04_kediler_ve_ozel_turler/album_cats_common_01_09.jpg", [f"common_{i:02d}" for i in range(1, 10)]),
        ("04_kediler_ve_ozel_turler/album_cats_common_10_18.jpg", [f"common_{i:02d}" for i in range(10, 19)]),
        ("04_kediler_ve_ozel_turler/album_cats_common_19_27.jpg", [f"common_{i:02d}" for i in range(19, 28)]),
        ("04_kediler_ve_ozel_turler/album_cats_rare_signature_9.jpg", [f"rare_{i:02d}" for i in range(1, 10)]),
    ]
    for rel, ids in sheets:
        sh = load_rgb(rel)
        for cid, box in zip(ids, grid_3x3):
            im = extract_box(sh, box, tol_hard=16, tol_soft=44, trim=True, pad=2)
            out = os.path.join(ART, "cats", "album", f"{cid}.png")
            save_png(im, out, max_dim=260)
            thumbs.append((out, cid))

    # 2 Legendary + 2 Secret (2x2)
    ls_sh = load_rgb("04_kediler_ve_ozel_turler/album_cats_legendary_and_secret_4.jpg")
    ls_boxes = [
        ("legend_01", (78, 28, 468, 510)),
        ("legend_02", (564, 28, 956, 510)),
        ("secret_01", (78, 514, 468, 998)),
        ("secret_02", (564, 514, 956, 998)),
    ]
    for cid, box in ls_boxes:
        im = extract_box(ls_sh, box, tol_hard=16, tol_soft=44, trim=True, pad=2)
        out = os.path.join(ART, "cats", "album", f"{cid}.png")
        save_png(im, out, max_dim=280)
        thumbs.append((out, cid))

    # Album state cards + hearts from extras
    ext = load_rgb("08_diger_ekranlar_ve_magaza/extras_sad_pamuk_chest_door_album_polaroid.jpg")
    ext_album = [
        ("card_locked", (40, 454, 300, 738), 240),
        ("card_secret", (298, 454, 558, 726), 240),
        ("card_golden", (554, 454, 814, 726), 240),
        ("heart_full", (222, 736, 308, 816), 80),
        ("heart_empty", (460, 736, 546, 816), 80),
    ]
    for name, box, mdim in ext_album:
        im = extract_box(ext, box, tol_hard=16, tol_soft=44, trim=True, pad=2)
        out = os.path.join(ART, "cats", "album", f"{name}.png")
        save_png(im, out, max_dim=mdim)
        thumbs.append((out, name))
    return thumbs


# ==============================================================================
# 7. ROOM OBSTACLES & 9 THANK-YOU CORNER PROPS
# ==============================================================================
def build_props():
    print("[7/11] Building room obstacles and 9 thank-you corner props...")
    thumbs = []
    s1 = load_rgb("06_engeller_ve_tesekkur_cizimleri/props_rooms_01_03_living_kitchen_library.jpg")
    s2 = load_rgb("06_engeller_ve_tesekkur_cizimleri/props_rooms_04_06_garden_attic_cabin.jpg")
    s3 = load_rgb("06_engeller_ve_tesekkur_cizimleri/props_rooms_07_09_beach_istanbul_kyoto.jpg")

    specs = [
        # (sheet, name, box, punch_holes)
        (s1, "obs_plant_0", (64, 26, 268, 294), False),
        (s1, "obs_plant_1", (342, 26, 546, 294), False),
        (s1, "obs_plant_2", (610, 26, 816, 294), False),
        (s1, "thanks_01", (920, 64, 1192, 270), True),
        (s1, "obs_teapot_0", (50, 318, 312, 542), True),
        (s1, "obs_teapot_1", (348, 318, 610, 542), True),
        (s1, "obs_cup_0", (648, 340, 822, 536), False),
        (s1, "thanks_02", (892, 318, 1224, 552), False),
        (s1, "obs_books_0", (74, 562, 370, 826), False),
        (s1, "obs_books_1", (454, 562, 748, 826), False),
        (s1, "thanks_03", (864, 594, 1214, 812), False),

        (s2, "obs_flower_pot_0", (90, 24, 284, 300), False),
        (s2, "obs_watering_can_0", (338, 76, 616, 292), True),
        (s2, "thanks_04", (926, 58, 1208, 282), False),
        (s2, "obs_box_0", (68, 318, 324, 558), False),
        (s2, "obs_chest_0", (374, 312, 642, 556), False),
        (s2, "thanks_05", (960, 302, 1168, 564), False),
        (s2, "obs_woodpile_0", (64, 562, 384, 824), False),
        (s2, "obs_woodpile_1", (460, 566, 774, 826), False),
        (s2, "thanks_06", (914, 598, 1216, 824), True),

        (s3, "obs_sandcastle_0", (58, 24, 350, 290), False),
        (s3, "obs_shell_0", (506, 54, 740, 272), False),
        (s3, "thanks_07", (906, 36, 1210, 294), True),
        (s3, "obs_geranium_0", (104, 288, 302, 558), False),
        (s3, "obs_simit_tray_0", (446, 318, 806, 554), False),
        (s3, "thanks_08", (964, 296, 1162, 552), False),
        (s3, "obs_bonsai_0", (90, 550, 340, 828), False),
        (s3, "obs_stone_lantern_0", (534, 558, 728, 828), False),
        (s3, "thanks_09", (932, 584, 1204, 810), False),
    ]
    for sheet, name, box, punch in specs:
        im = extract_box(sheet, box, tol_hard=16, tol_soft=44, punch_holes=punch, hole_tol=18, trim=True, pad=2)
        out = os.path.join(ART, "props", f"{name}.png")
        save_png(im, out, max_dim=220)
        thumbs.append((out, name))
    return thumbs


# ==============================================================================
# 8. UI ICONS (24 CORE + 6 SETTINGS + 10 CAT HOUSE SLOTS + DAILY QUESTS & DIFF)
# ==============================================================================
def build_ui_icons():
    print("[8/11] Building all UI icons...")
    thumbs = []

    # 24 Core icons (6x4)
    core = load_rgb("03_arayuz_kiti_ve_ikonlar/ui_icons_core_24.jpg")
    core_names = [
        "back", "settings", "house", "album", "calendar", "quests",
        "pajama", "zen", "moon", "lock", "undo", "restart",
        "hint_lantern", "fit_zoom", "share", "snowflake", "camera", "heart",
        "star", "golden_shard", "gift", "chest", "close_x", "check",
    ]
    punch_core = {"settings", "lock", "fit_zoom", "share"}
    cw, ch = core.size
    col_edges = [0, 240, 446, 650, 845, 1044, cw]
    row_edges = [0, 236, 428, 622, ch]
    for r in range(4):
        for c in range(6):
            name = core_names[r * 6 + c]
            box = (col_edges[c] + 6, row_edges[r] + 6, col_edges[c + 1] - 6, row_edges[r + 1] - 6)
            im = extract_box(core, box, tol_hard=16, tol_soft=44, punch_holes=(name in punch_core), hole_tol=20, trim=True, square=True)
            out = os.path.join(ART, "ui", "icons", f"{name}.png")
            save_png(im, out, max_dim=128)
            thumbs.append((out, name))

    # 16 Settings & Cat House slot icons (4x4 on 1024x1024)
    sc = load_rgb("03_arayuz_kiti_ve_ikonlar/ui_icons_settings_and_cat_house_16.jpg")
    sc_names = [
        "sec_audio", "sec_theme", "sec_language", "sec_accessibility",
        "sec_controls", "sec_assists", "slot_sofa", "slot_rug",
        "slot_lamp", "slot_curtain", "slot_plant", "slot_cat_bed",
        "slot_scratcher", "slot_shelf", "slot_painting", "slot_toy",
    ]
    punch_sc = {"slot_scratcher", "sec_audio"}
    c4 = [0, 256, 502, 752, 1024]
    r4 = [0, 256, 496, 756, 1024]
    for r in range(4):
        for c in range(4):
            name = sc_names[r * 4 + c]
            box = (c4[c] + 6, r4[r] + 6, c4[c + 1] - 6, r4[r + 1] - 6)
            if name == "sec_controls":
                # Open-wrist hand icon: close diagonal bottom-left wrist edge before floodfill!
                crop = sc.crop(box).convert("RGB")
                arr = np.asarray(crop, dtype=np.float32)
                bg = np.median(np.concatenate([arr[0, :], arr[-1, :], arr[:, 0], arr[:, -1]], axis=0), axis=0)
                dark = (arr[:, :, 0] < 135) & (arr[:, :, 1] < 115) & (arr[:, :, 2] < 100)
                ys, xs = np.where(dark)
                work = arr.copy()
                if len(xs) >= 2:
                    # Connect leftmost dark pixel (top of wrist) to bottommost dark pixel (bottom of wrist)
                    li = int(np.argmin(xs))
                    bi = int(np.argmax(ys))
                    tmp_im = Image.fromarray(work.astype(np.uint8), "RGB")
                    ImageDraw.Draw(tmp_im).line([(int(xs[li]), int(ys[li])), (int(xs[bi]), int(ys[bi]))], fill=(74, 59, 50), width=6)
                    work = np.asarray(tmp_im, dtype=np.float32)
                dist = np.linalg.norm(work - bg[None, None, :], axis=2)
                lbl, _ = ndimage.label(dist < 38.0)
                b_lbls = set(np.unique(np.concatenate([lbl[0, :], lbl[-1, :], lbl[:, 0], lbl[:, -1]])))
                b_lbls.discard(0)
                ext_bg = np.isin(lbl, list(b_lbls))
                od = np.linalg.norm(arr - bg[None, None, :], axis=2)
                alpha = np.ones(arr.shape[:2], dtype=np.float32)
                alpha[ext_bg & (od <= 16.0)] = 0.0
                mid = ext_bg & (od > 16.0) & (od < 38.0)
                alpha[mid] = np.clip((od[mid] - 16.0) / 22.0, 0.0, 1.0)
                out_rgb = arr.copy()
                semi = (alpha > 0.01) & (alpha < 0.99)
                out_rgb[semi] = np.clip((arr[semi] - (1.0 - alpha[semi][:, None]) * bg[None, :]) / np.maximum(alpha[semi], 0.14)[:, None], 0, 255)
                out_rgb[alpha <= 0.01] = 0.0
                im = pad_to_square(trim_alpha(Image.fromarray(np.dstack([out_rgb, alpha * 255.0]).astype(np.uint8), "RGBA"), pad=2))
            else:
                im = extract_box(sc, box, tol_hard=16, tol_soft=44, punch_holes=(name in punch_sc), hole_tol=18, trim=True, square=True)
            out = os.path.join(ART, "ui", "icons", f"{name}.png")
            save_png(im, out, max_dim=128)
            thumbs.append((out, name))

    # Daily Quest & Difficulty icons (pick unique non-duplicate icons from rows 1-3)
    dq = load_rgb("03_arayuz_kiti_ve_ikonlar/ui_icons_daily_quests_and_difficulty.jpg")
    dq_specs = [
        ("diff_easy", (55, 45, 228, 232), False),
        ("diff_medium", (252, 45, 444, 232), False),
        ("diff_hard", (460, 45, 640, 232), False),
        ("quest_blanket", (655, 50, 842, 228), False),
        ("quest_speed", (878, 45, 1018, 234), False),
        ("quest_hintless", (52, 238, 230, 428), False),
        ("quest_big_bed", (250, 244, 446, 422), False),
        ("quest_pet_cat", (656, 252, 842, 416), False),
        ("quest_buy_item", (1046, 256, 1244, 412), False),
        ("quest_peak", (452, 445, 648, 608), False),
    ]
    for name, box, punch in dq_specs:
        im = extract_box(dq, box, tol_hard=16, tol_soft=44, punch_holes=punch, trim=True, square=True)
        out = os.path.join(ART, "ui", "icons", f"{name}.png")
        save_png(im, out, max_dim=128)
        thumbs.append((out, name))
    return thumbs


# ==============================================================================
# 9. UI KIT (BUTTONS, CARDS, TOGGLES, SLIDERS, CHESTS, DOORWAY, POLAROID)
# ==============================================================================
def build_ui_kit():
    print("[9/11] Building UI kit, toggles, sliders, chests, doorway, polaroid...")
    thumbs = []
    kit = load_rgb("03_arayuz_kiti_ve_ikonlar/ui_buttons_cards_toggles_sliders.jpg")
    kit_items = [
        ("btn_primary_normal", (48, 62, 272, 182), 256),
        ("btn_primary_pressed", (278, 68, 484, 170), 256),
        ("btn_primary_disabled", (490, 62, 714, 176), 256),
        ("btn_secondary_normal", (48, 176, 272, 298), 256),
        ("btn_secondary_pressed", (278, 184, 484, 286), 256),
        ("btn_secondary_disabled", (490, 176, 714, 290), 256),
        ("card_panel", (762, 58, 1218, 324), 420),
        ("toggle_off", (48, 596, 360, 772), 220),
        ("toggle_on", (394, 596, 706, 772), 220),
    ]
    for name, box, mdim in kit_items:
        im = extract_box(kit, box, tol_hard=15, tol_soft=42, punch_holes=False, trim=True, pad=2)
        out = os.path.join(ART, "ui", "kit", f"{name}.png")
        save_png(im, out, max_dim=mdim)
        thumbs.append((out, name))

    # Clean circular buttons (exact circle mask so bottom neighbor never leaves a nub)
    for cname, cx, cy, cr in [
        ("btn_circle_normal", 155, 362, 54),
        ("btn_circle_pressed", 381, 362, 54),
        ("notif_dot", 1190, 342, 21),
        ("slider_grabber_fish", 983, 634, 44),
        ("slider_grabber_paw", 1020, 736, 44),
    ]:
        sub = kit.crop((cx - cr, cy - cr, cx + cr, cy + cr)).convert("RGBA")
        s_arr = np.asarray(sub, dtype=np.float32)
        yy, xx = np.ogrid[: 2 * cr, : 2 * cr]
        rr = np.sqrt((xx - cr) ** 2 + (yy - cr) ** 2)
        s_arr[:, :, 3] = np.clip((cr - 1.5 - rr) / 2.0, 0.0, 1.0) * 255.0
        out = os.path.join(ART, "ui", "kit", f"{cname}.png")
        mdim = 64 if cname.startswith(("slider_", "notif_")) else 144
        save_png(Image.fromarray(s_arr.astype(np.uint8), "RGBA"), out, max_dim=mdim)
        thumbs.append((out, cname))

    # Pill panel: floodfill the FULL closed pill first, then mirror its clean left half horizontally!
    pill_full = extract_box(kit, (762, 314, 1218, 446), tol_hard=15, tol_soft=42, punch_holes=False, trim=False)
    # Crop vertically to the pill body (skipping the top-right red dot which protrudes above y=26 in this crop)
    parr = np.asarray(pill_full)
    # Find pill top/bottom using the clean left half (x 20..220)
    left_alpha = parr[:, :225, 3] > 12
    ys, xs = np.where(left_alpha)
    if len(xs) > 0:
        x0 = max(0, int(xs.min()) - 2)
        y0 = max(0, int(ys.min()) - 2)
        y1 = min(parr.shape[0], int(ys.max()) + 3)
        left_half = pill_full.crop((x0, y0, 225, y1))
        right_mirror = left_half.transpose(Image.FLIP_LEFT_RIGHT)
        pill_clean = Image.new("RGBA", (left_half.width * 2, left_half.height), (0, 0, 0, 0))
        pill_clean.paste(left_half, (0, 0))
        pill_clean.paste(right_mirror, (left_half.width, 0))
        save_png(pill_clean, os.path.join(ART, "ui", "kit", "pill_panel.png"), max_dim=420)
    thumbs.append((os.path.join(ART, "ui", "kit", "pill_panel.png"), "pill_panel"))

    # Extras: weekly chests (closed / open), doorway transition, polaroid frame!
    ext = load_rgb("08_diger_ekranlar_ve_magaza/extras_sad_pamuk_chest_door_album_polaroid.jpg")
    for name, box, mdim in [
        ("chest_closed", (382, 130, 654, 392), 240),
        ("chest_open", (650, 74, 948, 398), 260),
        ("doorway", (954, 32, 1244, 428), 320),
    ]:
        im = extract_box(ext, box, tol_hard=16, tol_soft=44, trim=True, pad=2)
        out = os.path.join(ART, "ui", "kit", f"{name}.png")
        save_png(im, out, max_dim=mdim)
        thumbs.append((out, name))

    # Polaroid frame: cut outer taped Polaroid AND punch transparent inner photo window!
    pol = extract_box(ext, (886, 430, 1236, 834), tol_hard=16, tol_soft=44, punch_holes=False, trim=True, pad=2)
    p_arr = np.asarray(pol, dtype=np.float32)
    ph, pw = p_arr.shape[:2]
    # Inner photo rectangle is bounded by dark brown rectangle; floodfill from its center (pw*0.5, ph*0.44)
    is_line = (p_arr[:, :, 0] < 130) & (p_arr[:, :, 1] < 110) & (p_arr[:, :, 2] < 100)
    plbl, _ = ndimage.label(~is_line)
    win_lbl = plbl[int(ph * 0.44), int(pw * 0.5)]
    if win_lbl != 0:
        win_mask = (plbl == win_lbl)
        p_arr[win_mask, 3] = 0.0
    pol_im = Image.fromarray(p_arr.astype(np.uint8), "RGBA")
    save_png(pol_im, os.path.join(ART, "cat_house", "polaroid_frame.png"), max_dim=480)
    thumbs.append((os.path.join(ART, "cat_house", "polaroid_frame.png"), "polaroid_frame"))
    return thumbs


# ==============================================================================
# 10. CAT HOUSE 4 FULL STYLE ROOMS
# ==============================================================================
def build_cat_house():
    print("[10/11] Building 4 Cat House room style backgrounds...")
    thumbs = []
    mapping = [
        ("07_kedi_evi_4_stil/cat_house_living_warm_classic.jpg", "living_warm_classic.jpg"),
        ("07_kedi_evi_4_stil/cat_house_living_pastel_meadow.jpg", "living_pastel_meadow.jpg"),
        ("07_kedi_evi_4_stil/cat_house_bedroom_scandinavian_wood.jpg", "bedroom_scandinavian_wood.jpg"),
        ("07_kedi_evi_4_stil/cat_house_bedroom_starry_velvet_night.jpg", "bedroom_starry_velvet_night.jpg"),
    ]
    for rel, out_name in mapping:
        im = load_rgb(rel)
        out = os.path.join(ART, "cat_house", out_name)
        save_jpg(im, out, max_w=960, quality=88)
        thumbs.append((out, out_name[:-4]))
    return thumbs


# ==============================================================================
# 11. PAJAMA PARTY (7 STAGES + GRAND REWARD CAT) & ZEN MODE (HEADER + 11 SHAPES)
# ==============================================================================
def build_pajama_and_zen():
    print("[11/11] Building Pajama Party & Zen Mode artwork...")
    thumbs = []

    paj = load_rgb("08_diger_ekranlar_ve_magaza/event_pajama_party_items_and_reward.jpg")
    navy = (40, 33, 66)
    paj_items = [
        ("stage_0", (92, 108, 300, 338), 160),   # hot milk
        ("stage_1", (346, 128, 560, 338), 160),  # plaid pajama
        ("stage_2", (30, 348, 232, 552), 160),   # long socks
        ("stage_3", (232, 348, 434, 552), 160),  # sleep mask
        ("stage_4", (436, 348, 646, 552), 160),  # pillow fort
        ("stage_5", (96, 570, 330, 798), 160),   # star slippers
        ("stage_6", (358, 552, 604, 808), 160),  # pajama finale cat
        ("grand_reward_cat", (634, 152, 1244, 806), 360),
    ]
    for name, box, mdim in paj_items:
        im = extract_box(paj, box, bg_color=navy, tol_hard=22, tol_soft=54, punch_holes=False, trim=False)
        if name == "stage_0":
            # Mask out fairy light bulb in top-left corner of crop
            parr = np.asarray(im, dtype=np.uint8).copy()
            parr[:44, :46, 3] = 0
            im = Image.fromarray(parr, "RGBA")
        elif name == "grand_reward_cat":
            # Mask out fairy light bulbs in very top-left & top-right corners (well clear of cat)
            parr = np.asarray(im, dtype=np.uint8).copy()
            parr[:65, :85, 3] = 0
            parr[:50, -60:, 3] = 0
            im = Image.fromarray(parr, "RGBA")
        im = trim_alpha(im, pad=3)
        out = os.path.join(ART, "pajama", f"{name}.png")
        save_png(im, out, max_dim=mdim)
        thumbs.append((out, f"paj_{name}"))

    # Zen header + 11 board shape icons
    zen = load_rgb("08_diger_ekranlar_ve_magaza/zen_mode_header_and_11_board_shapes.jpg")
    header = extract_box(zen, (395, 62, 875, 464), tol_hard=14, tol_soft=40, punch_holes=False, trim=True, pad=4)
    save_png(header, os.path.join(ART, "zen", "zen_header_cat.png"), max_dim=360)
    thumbs.append((os.path.join(ART, "zen", "zen_header_cat.png"), "zen_header_cat"))

    zen_shapes = [
        ("shape_rect", (76, 484, 266, 632)),
        ("shape_heart", (286, 484, 452, 632)),
        ("shape_cat_head", (474, 480, 644, 636)),
        ("shape_paw", (670, 480, 822, 636)),
        ("shape_fish", (842, 492, 1024, 622)),
        ("shape_moon", (1042, 482, 1192, 636)),
        ("shape_cup", (170, 666, 360, 796)),
        ("shape_house", (374, 652, 542, 808)),
        ("shape_star", (562, 650, 728, 810)),
        ("shape_cloud", (740, 664, 936, 798)),
        ("shape_leaf", (960, 652, 1094, 808)),
    ]
    for name, box in zen_shapes:
        # Punch door hole in house and handle hole in cup
        punch = name in ("shape_cup", "shape_house")
        im = extract_box(zen, box, tol_hard=18, tol_soft=48, punch_holes=punch, hole_tol=24, trim=True, square=True)
        out = os.path.join(ART, "zen", f"{name}.png")
        save_png(im, out, max_dim=96)
        thumbs.append((out, name))
    return thumbs


def main():
    t1 = build_icons_and_logos()
    t2 = build_rooms_and_floors()
    t3 = build_blankets()
    t4 = build_board_and_vfx()
    t5 = build_cats_gameplay()
    t6 = build_album_cats()
    t7 = build_props()
    t8 = build_ui_icons()
    t9 = build_ui_kit()
    t10 = build_cat_house()
    t11 = build_pajama_and_zen()

    # Build verification contact sheets (Day/Night split backdrop so halos jump out immediately!)
    make_contact_sheet(t1 + t3, os.path.join(SCRATCH, "sheet_01_icons_blankets.png"), thumb=128, cols=5)
    make_contact_sheet(t4, os.path.join(SCRATCH, "sheet_02_board_vfx.png"), thumb=120, cols=6)
    make_contact_sheet(t5, os.path.join(SCRATCH, "sheet_03_cats_gameplay.png"), thumb=136, cols=6)
    make_contact_sheet(t6, os.path.join(SCRATCH, "sheet_04_album_cats.png"), thumb=110, cols=8)
    make_contact_sheet(t7, os.path.join(SCRATCH, "sheet_05_props_obstacles.png"), thumb=120, cols=6)
    make_contact_sheet(t8, os.path.join(SCRATCH, "sheet_06_ui_icons.png"), thumb=100, cols=8)
    make_contact_sheet(t9 + t10 + t11, os.path.join(SCRATCH, "sheet_07_kit_pajama_zen.png"), thumb=120, cols=7)
    make_contact_sheet(t2, os.path.join(SCRATCH, "sheet_08_rooms_floors.png"), thumb=140, cols=6)

    # Print total size report
    total_bytes = 0
    file_count = 0
    for root_dir in (ART, ICON):
        for r, _, files in os.walk(root_dir):
            for f in files:
                if f.endswith((".png", ".jpg")):
                    total_bytes += os.path.getsize(os.path.join(r, f))
                    file_count += 1
    print(f"DONE: {file_count} image assets extracted, total {total_bytes / (1024*1024):.2f} MB")


if __name__ == "__main__":
    main()
