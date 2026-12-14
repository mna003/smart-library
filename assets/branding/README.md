# Golden Bookmark production artwork

`golden_bookmark_master.svg` is the supplied approved symbol geometry. The light, dark, and monochrome SVGs preserve that silhouette and vary only the color treatment. Horizontal and centered lockups use Inter and the approved tagline.

Raster exports are generated locally from these SVG sources with ImageMagick:

```sh
python3 scripts/generate_brand_assets.py
```

Key outputs:

- `golden_bookmark_symbol_dark.png` and `golden_bookmark_symbol_light.png`: transparent high-resolution symbol artwork.
- `square_launcher_master.png`: 1024 px Obsidian launcher master.
- `adaptive_foreground_master.png` and `monochrome_icon_master.png`: adaptive icon exports.
- `android/app/src/main/res/mipmap-*`: legacy density launcher and round icons.
- `android/app/src/main/res/drawable-*/`: adaptive foreground, themed monochrome and adaptive foreground / monochrome resources. The native splash uses the hand-sized vector at `android/app/src/main/res/drawable/launch_brand_symbol.xml`; its content is centered with Android 12 safe-area padding.

The Flutter app paints the approved vector geometry at runtime so its in-app mark stays sharp at any display size and can reveal the gold bookmark during splash. The asset directory is registered in `pubspec.yaml` for design handoff and tests. No external logo service, downloaded artwork or additional package is used.
