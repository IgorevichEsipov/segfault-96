# Credits & Licenses

## Original content (this project)

Everything in this game was made for it, procedurally, with no third-party assets.

| Asset | How it was made | Source |
|---|---|---|
| 3D models (office, 40 props, 6 rigged characters, animations) | Blender Python scripts | `tools/blender/*.py`, `tools/blender/human_body.py` |
| Character texture atlases (clothes, skin, faces) | painted procedurally, ambient occlusion baked in Blender (Cycles) | `tools/blender/human_body.py` |
| Textures (carpet, ceiling, walls, poster, vending front...) | procedural, generated in Python | `tools/blender/make_textures.py` |
| Dialog portraits | Blender EEVEE renders of our own models | `tools/blender/render_portraits.py` |
| Pixel fonts (UI, bold, mono) | hand-designed 5x7 glyphs | `tools/font/make_font.py` |
| Music ("lounge" and "lounge_tense" loops) | composed and synthesized with numpy (FM electric piano, vibraphone, bass, brushed drums) | `tools/audio/make_audio.py` |
| Sound effects (clicky keyboard, footsteps, modem, elevator ding, floppy, error chime...) | synthesized with numpy | `tools/audio/make_audio.py` |
| Desktop UI, icons, cursors, screensaver | drawn in code | `scripts/ui/win_theme.gd`, `scripts/crt/*` |
| Writing and dialog | original | `data/dialog.json`, `data/levels/*.json` |

"PANES 96", "BugTrack Studio", "PaneMail", "Bug Sweeper", and "Flying Mugs" are fictional, original
homages to mid-90s software. No real operating-system names, logos, sounds, fonts, or trademarked
characters are used. The startup chord, error chime, and modem handshake are our own synthesis.

## Tools

- **Godot Engine 4.7.2**: MIT License. https://godotengine.org/license
- **Blender 5.3** (asset generation only, not shipped): GPL. Files produced by Blender belong to
  their author.
- **numpy** (bundled with Blender, used by the tool scripts): BSD License.

## Third-party audio / art

None. Everything is original, so there are no CC0 or other third-party assets to attribute.
