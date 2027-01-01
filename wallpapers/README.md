# Wallpapers

The active wallpaper is generated per Sway output at runtime. The
`cyberganesha-wallpaper` user service starts with the Sway session, reads
`sources/ganesha-braille.txt`, renders an SVG at each output's current pixel
size, and applies it with `swaymsg output <name> bg <path> fill`. It also
watches Sway output events, so hotplug, rotation, and resolution changes
regenerate the affected background.

The artwork combines a subtle ambient Matrix-rain field across the full display
with a brighter rain layer clipped to the Ganesha mask. Braille comes from
Terminess Nerd Font; katakana uses Noto Sans Mono CJK JP. Brighter rain
highlights are arranged into subtle `ॐ` symbols beside the Ganesha, or above
and below it on narrower displays.

To preview a specific output size and reapply the current outputs:

```sh
cyberganesha-wallpaper render --width 3840 --height 2160 --output /tmp/wallpaper.svg
cyberganesha-wallpaper apply
```

## Archived previews

These earlier static files are still seeded into `~/wallpapers` for reference.
They are no longer used as the active Sway background.

- `01-matrix-glow.svg` — the oldest OpenCode version: a quiet Matrix rain
  field with phosphor glow and the “wake up, Neo...” caption.
- `02-braille-direct.svg` — direct Braille rendering with a faint full-screen
  Matrix texture.
- `03-braille-mask-katakana.svg` — Braille Ganesha mask with katakana/digit
  Matrix rain clipped inside.
- `sources/ganesha-matrix.txt` — the source character used by the converted
  `04-matrix-mosaic.svg` artwork.
- `04-matrix-mosaic.svg` — the converted character mosaic from
  `sources/ganesha-matrix.txt`, replacing Braille cells with Matrix
  characters.
- `sources/ganesha-braille.txt` — the source Braille character grid used by
  the runtime wallpaper and the earlier Braille previews.
- `06-braille-mask-no-caption.svg` — caption-free iteration of `03`, preserving
  the Ganesha artwork and katakana rain. The original remains available.
- `05-glpaper-matrix.glsl` — the live shader experiment. It needs glpaper and
  is not used by Sway.
