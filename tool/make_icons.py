#!/usr/bin/env python3
"""Makes the app icons, splash logo and store pictures from the APPRO logo.

Run from the repository root after changing assets/images/appro_logo.png:

    python3 tool/make_icons.py

Needs Pillow and numpy (pip install pillow numpy).

The logo is flat art in three colours: rust, white and gold. Each pixel is
split into how much white and how much gold it holds, so the logo can be
placed on any background and resized cleanly. When it is made bigger than the
original, the edges are kept sharp instead of going blurry.
"""

import json
import os

import numpy as np
from PIL import Image, ImageDraw

LOGO = 'assets/images/appro_logo.png'
RES = 'android/app/src/main/res'

RUST = np.array([151, 59, 16], dtype=np.float64)   # #973B10, AppColors.rust
WHITE = np.array([255, 255, 255], dtype=np.float64)
GOLD = np.array([208, 174, 90], dtype=np.float64)  # #D0AE5A, AppColors.gold
RUST_HEX = '#973B10'
CREAM_HEX = '#FAF6EF'

# Android density buckets: pixels per dp.
DENSITIES = {'mdpi': 1, 'hdpi': 1.5, 'xhdpi': 2, 'xxhdpi': 3, 'xxxhdpi': 4}


def load_layers():
    """Returns (white, gold) coverage maps of the logo, cropped to its content."""
    rgb = np.asarray(Image.open(LOGO).convert('RGB'), dtype=np.float64)
    a = np.stack([WHITE - RUST, GOLD - RUST], axis=1)  # 3x2
    solve = np.linalg.pinv(a)                           # 2x3
    wg = (rgb - RUST) @ solve.T                         # HxWx2
    wg = np.clip(wg, 0, 1)
    total = wg.sum(axis=2, keepdims=True)
    wg = np.where(total > 1, wg / np.maximum(total, 1e-9), wg)

    recon = RUST + wg[..., :1] * (WHITE - RUST) + wg[..., 1:] * (GOLD - RUST)
    error = np.abs(recon - rgb).max()
    if error > 40:
        raise SystemExit(f'The logo has colours other than rust, white and gold (error {error:.0f}).')

    ink = wg.sum(axis=2) > 0.02
    ys, xs = np.nonzero(ink)
    top, bottom, left, right = ys.min(), ys.max() + 1, xs.min(), xs.max() + 1
    return wg[top:bottom, left:right, 0], wg[top:bottom, left:right, 1]


def resize_layer(layer, size):
    """Resizes one coverage map. Bigger than the original keeps sharp edges."""
    h, w = layer.shape
    scale = size[0] / w
    img = Image.fromarray(layer.astype(np.float32), mode='F')
    if scale <= 1:
        out = np.asarray(img.resize(size, Image.LANCZOS), dtype=np.float64)
        return np.clip(out, 0, 1)
    out = np.asarray(img.resize(size, Image.BICUBIC), dtype=np.float64)
    # The original's 1-pixel soft edge became `scale` pixels wide; narrow it back.
    return np.clip((out - 0.5) * scale + 0.5, 0, 1)


def render_logo(layers, width):
    """The logo as a transparent RGBA picture `width` pixels wide."""
    white, gold = layers
    height = max(1, round(width * white.shape[0] / white.shape[1]))
    w = resize_layer(white, (width, height))
    g = resize_layer(gold, (width, height))
    total = w + g
    over = total > 1
    w[over] /= total[over]
    g[over] /= total[over]
    alpha = np.clip(w + g, 0, 1)
    safe = np.maximum(alpha, 1e-6)[..., None]
    rgb = (w[..., None] * WHITE + g[..., None] * GOLD) / safe
    rgba = np.dstack([np.clip(rgb, 0, 255), alpha * 255]).round().astype(np.uint8)
    return Image.fromarray(rgba, mode='RGBA')


def canvas(size, colour=None):
    return Image.new('RGBA', size, colour if colour else (0, 0, 0, 0))


def place(base, logo):
    """Pastes the logo in the centre of base."""
    x = (base.width - logo.width) // 2
    y = (base.height - logo.height) // 2
    base.alpha_composite(logo, (x, y))
    return base


def rust_rgba():
    return tuple(int(v) for v in RUST) + (255,)


def save(img, path):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    img.save(path, optimize=True)
    print('wrote', path, img.size)


def legacy_icon(layers, px):
    """Square icon for Android 7 and older launchers: rounded rust tile."""
    scale = 4  # draw the tile big, then shrink, for smooth corners
    big = px * scale
    tile = canvas((big, big))
    inset = round(big / 24)
    ImageDraw.Draw(tile).rounded_rectangle(
        (inset, inset, big - inset - 1, big - inset - 1), radius=round(big * 0.18), fill=rust_rgba())
    tile = tile.resize((px, px), Image.LANCZOS)
    return place(tile, render_logo(layers, round(px * 0.80)))


def main():
    layers = load_layers()

    for name, d in DENSITIES.items():
        # Android 7 and older.
        save(legacy_icon(layers, round(48 * d)), f'{RES}/mipmap-{name}/ic_launcher.png')
        # Android 8 and newer: the logo layer of the adaptive icon (108 dp).
        # The launcher may cut the icon to a circle 66 dp wide; 62 dp of logo fits inside it.
        fg = round(108 * d)
        save(place(canvas((fg, fg)), render_logo(layers, round(62 * d))), f'{RES}/mipmap-{name}/ic_launcher_foreground.png')
        # Logo on the start-up screen of Android 11 and older.
        save(render_logo(layers, round(140 * d)), f'{RES}/drawable-{name}/launch_logo.png')

    # Web build (used for previews).
    save(place(canvas((512, 512), rust_rgba()), render_logo(layers, 410)), 'web/icons/Icon-512.png')
    save(place(canvas((192, 192), rust_rgba()), render_logo(layers, 154)), 'web/icons/Icon-192.png')
    save(place(canvas((512, 512), rust_rgba()), render_logo(layers, 330)), 'web/icons/Icon-maskable-512.png')
    save(place(canvas((192, 192), rust_rgba()), render_logo(layers, 124)), 'web/icons/Icon-maskable-192.png')
    save(place(canvas((32, 32), rust_rgba()), render_logo(layers, 30)), 'web/favicon.png')

    # Play Store listing.
    save(place(canvas((512, 512), rust_rgba()), render_logo(layers, 390)).convert('RGB'), 'store/play-icon-512.png')
    save(place(canvas((1024, 500), rust_rgba()), render_logo(layers, 620)).convert('RGB'), 'store/feature-graphic-1024x500.png')

    with open('web/manifest.json', encoding='utf-8') as f:
        manifest = json.load(f)
    manifest.update({
        'name': 'APPRO',
        'short_name': 'APPRO',
        'description': 'Stock, jobs and pay for APPRO Bath Accessories.',
        'background_color': CREAM_HEX,
        'theme_color': RUST_HEX,
    })
    with open('web/manifest.json', 'w', encoding='utf-8') as f:
        json.dump(manifest, f, indent=4, ensure_ascii=False)
        f.write('\n')
    print('updated web/manifest.json')


if __name__ == '__main__':
    main()
