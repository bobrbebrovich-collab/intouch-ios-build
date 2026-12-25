# Patterns of the InTouch wallpapers

The patterns of the page (walls 0, 1, 7-22, 30, 64-77, 80), drawn again. Colours, numbers and names stay.

- `sets.js` says what each pattern is made of. Icons that were good come unchanged from `old-icons.json`; new ones come from the theme files, `tidy.js` holds the corrected versions.
- `node tiles.js` packs the icons into tiles that repeat without a seam (`out/`), `node check.js out.png chat sea` draws the new icons large, `node seam.js out` compares the edges.
- `python3 -I apply.py page.html new.html` puts the tiles into the page. It stops if the page has other variables than expected.
- Pictures of the list of wallpapers: `node render.js new.html shots thumb 0 1 7 ...`, `python3 thumbs.py shots`, then `apply.py` again.
- `node render.js new.html full full 0 1 ...` gives whole wallpapers, 1179x2556.

The iPhone app shows its own pictures (`Web/NativeWalls`): run `walls-from-page.js`, `walls-new.py` and `walls-pack.py` on the new page before the next build.

## Five grey wallpapers (89-93: cave, prison, stars, Egypt, wood)

- `python3 gray.py` packs the drawings `../light-*.svg`, one neutral copy for both themes. `python3 -I apply-gray.py page.html new.html` adds them to the page, after `apply.py`.
- Their thumbnails: `node render.js new.html shots thumb 89 90 91 92 93`, `python3 thumbs.py shots gray`, then `apply-gray.py` again on the page without them.
- The page draws a wallpaper when it is first shown (`gray445`), and gives it the bubbles of wallpaper 1.
- The iPhone app needs `NativeWalls/<light|dark>-<89..93>-1` pictures, and in `InTouch.swift` the walls 89-93 must take the palette of wall 1: now a number past the end of the list takes the last one.
