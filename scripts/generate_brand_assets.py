#!/usr/bin/env python3
"""Regenerate Golden Bookmark PNG and Android density resources using ImageMagick."""
from pathlib import Path
import shutil
import subprocess
import sys

ROOT = Path(__file__).resolve().parent.parent
BRAND = ROOT / 'assets' / 'branding'
RES = ROOT / 'android' / 'app' / 'src' / 'main' / 'res'
CONVERT = shutil.which('convert')


def render(source: Path, target: Path, dimensions: str) -> None:
    if not CONVERT:
        raise RuntimeError('ImageMagick convert is required to regenerate the PNG assets.')
    target.parent.mkdir(parents=True, exist_ok=True)
    subprocess.run([
        CONVERT, '-background', 'none', '-density', '300', str(source),
        '-resize', dimensions, '-strip', '-depth', '8', '-define',
        'png:compression-level=9', str(target),
    ], check=True)


def main() -> int:
    outputs = [
        (BRAND / 'golden_bookmark_dark.svg', BRAND / 'golden_bookmark_symbol_dark.png', '960x640!'),
        (BRAND / 'golden_bookmark_light.svg', BRAND / 'golden_bookmark_symbol_light.png', '960x640!'),
        (BRAND / 'square_launcher_master.svg', BRAND / 'square_launcher_master.png', '1024x1024!'),
        (BRAND / 'adaptive_foreground.svg', BRAND / 'adaptive_foreground_master.png', '864x864!'),
        (BRAND / 'monochrome_icon.svg', BRAND / 'monochrome_icon_master.png', '864x864!'),
    ]
    for source, target, dimensions in outputs:
        render(source, target, dimensions)

    for density, scale in (
        ('mdpi', 1), ('hdpi', 1.5), ('xhdpi', 2),
        ('xxhdpi', 3), ('xxxhdpi', 4),
    ):
        mipmap = RES / f'mipmap-{density}'
        drawable = RES / f'drawable-{density}'
        launcher = mipmap / 'ic_launcher.png'
        render(BRAND / 'square_launcher_master.svg', launcher, f'{round(48 * scale)}x{round(48 * scale)}!')
        shutil.copyfile(launcher, mipmap / 'ic_launcher_round.png')
        render(BRAND / 'adaptive_foreground.svg', drawable / 'ic_launcher_foreground.png', f'{round(108 * scale)}x{round(108 * scale)}!')
        render(BRAND / 'monochrome_icon.svg', drawable / 'ic_launcher_monochrome.png', f'{round(108 * scale)}x{round(108 * scale)}!')
    print('Golden Bookmark raster assets regenerated.')
    return 0


if __name__ == '__main__':
    try:
        raise SystemExit(main())
    except (OSError, RuntimeError, subprocess.CalledProcessError) as error:
        print(f'Brand asset generation failed: {error}', file=sys.stderr)
        raise SystemExit(1)
