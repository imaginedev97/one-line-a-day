# One Line a Day logo

**Moonline:** a crescent moon over a single line, the one line you write each night.

| File | Use |
|---|---|
| `logo-icon` | App icon, profile pictures, store listing |
| `logo-mark-amber` / `-dark` / `-white` | The mark on its own (favicons, small spaces) |
| `logo-horizontal-on-dark` / `-on-light` | Website header, emails, store graphics (transparent background) |
| `logo-horizontal-dark-bg` | Same, with the night background included |
| `logo-horizontal-white` / `-ink` | One-colour printing |
| `logo-stacked-dark` / `-light` | Splash, posters, press kit, with the tagline |

Every logo comes as SVG (vector, any size) and PNG.

## Colours
- Amber `#F2B66D` (mark on dark)
- Deep amber `#B7792F` (mark on light, for contrast)
- Night `#12141C` (background)
- Moon white `#ECEAF2` (name on dark)
- Ink `#1E1B16` (name on light)

## Type
- Name: DM Sans Bold
- Tagline: Crimson Text Italic

The text is converted to outlines in the SVGs, so no fonts are needed.

## Rules
- Leave clear space around the logo at least as wide as the line under the moon.
- Don't recolour, stretch, rotate, outline or add shadows to the mark.
- The mark must be at least 24 px (or 6 mm in print) tall.

To regenerate: `python3 assets/logo/make_logo.py assets/logo` (needs fonttools and cairosvg).
