"""Generates every Linewild app icon from the two owner-supplied PNGs.

Run from app/:  python scripts/linewild_icons.py   (needs Pillow and numpy)

Sources:
  images/linewild_icon_1024.png  the glass tile, cropped square (1024 px)
  images/linewild_icon_full.png  the tile with its glow on dark (1254 px)

flutter_launcher_icons wraps the adaptive foreground in a 16% inset, which
would shrink the tile below the 60% the design asks for, so the Android
icons are written here instead.
"""

import os
import shutil

import numpy as np
from PIL import Image, ImageDraw

ICON = Image.open('images/linewild_icon_1024.png').convert('RGBA')
# Desktop icons: the tile with transparent corners from 48 px up, and the
# simplified small art for 16-32 px.
DESKTOP = Image.open('images/linewild_icon_1024_transparent.png').convert('RGBA')
SMALL = Image.open('images/linewild_icon_small.png').convert('RGBA')
ICO_SIZES = (16, 20, 24, 32, 48, 64, 128, 256)


def desktop_icon(size):
    source = SMALL if size <= 32 else DESKTOP
    icon = source.resize((size, size), Image.LANCZOS)
    # Resampling bleeds a trace of the glow into the corners; keep them
    # fully transparent.
    alpha = icon.getchannel('A').point(lambda a: 0 if a < 8 else a)
    icon.putalpha(alpha)
    return icon
FULL = Image.open('images/linewild_icon_full.png').convert('RGBA')
BACKGROUND = '#0D0F12'
FOREGROUND_SCALE = 0.60
RES = 'android/app/src/main/res'
DENSITIES = {'mdpi': 1, 'hdpi': 1.5, 'xhdpi': 2, 'xxhdpi': 3, 'xxxhdpi': 4}


def on_canvas(image, size, scale):
    canvas = Image.new('RGBA', (size, size), (0, 0, 0, 0))
    inner = round(size * scale)
    offset = (size - inner) // 2
    canvas.paste(image.resize((inner, inner), Image.LANCZOS), (offset, offset))
    return canvas


def monochrome_source():
    """The neon line alone, white on transparent (for themed icons)."""
    a = np.array(ICON).astype(int)
    r, g, b = a[..., 0], a[..., 1], a[..., 2]
    strength = np.clip((g - np.maximum(r, b) - 90) / 80, 0, 1)
    out = np.zeros_like(a)
    out[..., :3] = 255
    out[..., 3] = (strength * 255).astype(int)
    return Image.fromarray(out.astype('uint8'), 'RGBA')


def write(image, path, size=None):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    if size:
        image = image.resize((size, size), Image.LANCZOS)
    image.save(path)


def round_crop(image):
    mask = Image.new('L', image.size, 0)
    ImageDraw.Draw(mask).ellipse((0, 0, image.size[0] - 1, image.size[1] - 1), fill=255)
    out = Image.new('RGBA', image.size, (0, 0, 0, 0))
    out.paste(image, (0, 0), mask)
    return out


def android():
    # One icon set in main/ for every flavor; drop old per-flavor overrides.
    for flavor in ('main', 'development', 'production'):
        res = f'android/app/src/{flavor}/res'
        for folder in os.listdir(res):
            path = os.path.join(res, folder)
            if folder.startswith('mipmap'):
                shutil.rmtree(path)
            elif folder.startswith('drawable'):
                for name in os.listdir(path):
                    if name.startswith('ic_launcher'):
                        os.remove(os.path.join(path, name))
        bg = os.path.join(res, 'values', 'ic_launcher_background.xml')
        if os.path.exists(bg):
            os.remove(bg)
    foreground = on_canvas(ICON, 1024, FOREGROUND_SCALE)
    mono = on_canvas(monochrome_source(), 1024, FOREGROUND_SCALE)
    legacy_round = round_crop(ICON)
    for density, factor in DENSITIES.items():
        write(ICON, f'{RES}/mipmap-{density}/ic_launcher.png', round(48 * factor))
        write(legacy_round, f'{RES}/mipmap-{density}/ic_launcher_round.png', round(48 * factor))
        write(foreground, f'{RES}/drawable-{density}/ic_launcher_foreground.png', round(108 * factor))
        write(mono, f'{RES}/drawable-{density}/ic_launcher_monochrome.png', round(108 * factor))
    adaptive = (
        '<?xml version="1.0" encoding="utf-8"?>\n'
        '<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">\n'
        '    <background android:drawable="@color/ic_launcher_background"/>\n'
        '    <foreground android:drawable="@drawable/ic_launcher_foreground"/>\n'
        '    <monochrome android:drawable="@drawable/ic_launcher_monochrome"/>\n'
        '</adaptive-icon>\n'
    )
    os.makedirs(f'{RES}/mipmap-anydpi-v26', exist_ok=True)
    for name in ('ic_launcher', 'ic_launcher_round'):
        with open(f'{RES}/mipmap-anydpi-v26/{name}.xml', 'w', newline='\n') as f:
            f.write(adaptive)
    with open(f'{RES}/values/ic_launcher_background.xml', 'w', newline='\n') as f:
        f.write(
            '<?xml version="1.0" encoding="utf-8"?>\n<resources>\n'
            f'    <color name="ic_launcher_background">{BACKGROUND}</color>\n'
            '</resources>\n'
        )
    write(ICON, 'android/app/src/main/ic_launcher-playstore.png', 512)
    write(ICON, 'android/app/src/development/ic_launcher-playstore.png', 512)


def windows():
    images = [desktop_icon(size) for size in ICO_SIZES]
    for name in ('app_icon.ico', 'app_icon_nightly.ico', ):
        images[-1].save(
            f'windows/runner/resources/{name}',
            format='ICO',
            sizes=[(size, size) for size in ICO_SIZES],
            append_images=images[:-1],
        )
    images[-1].save(
        'images/file.ico',
        format='ICO',
        sizes=[(size, size) for size in ICO_SIZES],
        append_images=images[:-1],
    )


def linux():
    base = 'linux/debian/usr/share/icons/hicolor'
    for size in (16, 24, 32, 48, 64, 128, 256, 512):
        write(desktop_icon(size), f'{base}/{size}x{size}/apps/io.github.owuorbruce.linewild.png')
    write(desktop_icon(128), 'linux/branding/nightly-128.png')
    write(desktop_icon(256), 'linux/branding/nightly-256.png')


def splash():
    # Android 12+ masks the splash icon to a circle of 2/3 the canvas; keep
    # the tile inside it.
    canvas = 1152
    tile = round(canvas * 2 / 3 / 1.18)
    full = round(tile * 1254 / 900)
    write(on_canvas(FULL, canvas, full / canvas), 'images/linewild/splash_android12.png')


if __name__ == '__main__':
    android()
    windows()
    linux()
    splash()
    print('Linewild icons written.')
