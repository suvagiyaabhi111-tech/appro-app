"""Saves the Play Store screenshots from tool/screenshots/play/ in
store/screenshots/ as PNGs without transparency (Google Play refuses alpha).

Run tool/screenshots/play_store_test.dart with --update-goldens first.
"""

from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
SOURCE = ROOT / 'tool' / 'screenshots' / 'play'
TARGET = ROOT / 'store' / 'screenshots'
CREAM = (0xFA, 0xF6, 0xEF)


def main():
    shots = sorted(SOURCE.glob('*/*.png'))
    if not shots:
        raise SystemExit('No screenshots in tool/screenshots/play/. Run the play_store_test.dart first.')
    for shot in shots:
        image = Image.open(shot).convert('RGBA')
        flat = Image.new('RGB', image.size, CREAM)
        flat.paste(image, mask=image.getchannel('A'))
        out = TARGET / shot.parent.name / shot.name
        out.parent.mkdir(parents=True, exist_ok=True)
        flat.save(out, optimize=True)
        print(out.relative_to(ROOT), flat.size)


if __name__ == '__main__':
    main()
