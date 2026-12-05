# Credits & Licenses

## Original content (this project)

Everything in this game was made for it, procedurally, with no third-party assets.

| Asset | How it was made | Source |
|---|---|---|
| 3D models (office, 40 props, 6 rigged characters, animations) | Blender Python scripts | `tools/blender/*.py` |
| Corporate Ladder pinball table (original design): playfield art and ramp | modelled and rendered in Blender from the layout data | `tools/blender/build_pinball_table.py`, `data/pinball_table.json` |
| STACK OVERFLOW (original falling-block puzzle) and the pinball rules/physics | written for this game | `scripts/crt/stack_app.gd`, `scripts/crt/pinball_app.gd` |
| Character texture atlases (clothes, skin, faces) | painted procedurally in the pack's atlas layout | `tools/blender/build_pack_cast.py`, `tools/blender/ps1_office_pack/` |
| Textures (carpet, ceiling, walls, poster, vending front...) | procedural, generated in Python | `tools/blender/make_textures.py` |
| Dialog portraits | Blender EEVEE renders of our own models | `tools/blender/render_portraits.py` |
| Pixel fonts (UI, bold, mono) | hand-designed 5x7 glyphs | `tools/font/make_font.py` |
| Music ("lounge" and "lounge_tense" loops) | composed and synthesized with numpy (FM electric piano, vibraphone, bass, brushed drums) | `tools/audio/make_audio.py` |
| Title / trailer themes | cinematic pad + pulse beds (numpy); teaser VO is original script, synthesized locally for marketing | `tools/audio/make_trailer_theme.py`, `marketing/TRAILER_NOTES_90s.md` |
| Sound effects (clicky keyboard, footsteps, modem, elevator ding, floppy, error chime...) | synthesized with numpy | `tools/audio/make_audio.py` |
| Headphone tracks (grunge, G-funk, country, boy-band pop, power ballad loops) | composed and synthesized with numpy; original melodies and progressions, no samples, no real songs. The band names and song titles are made up | `tools/audio/make_walkman.py` |
| Desktop UI, icons, cursors, screensaver | drawn in code | `scripts/ui/win_theme.gd`, `scripts/crt/*` |
| Writing and dialog | original | `data/dialog.json`, `data/levels/*.json`, `data/days.json`, `data/mystery.json` |
| ERP terminal (green-phosphor ledger console) | drawn in code | `scripts/office/erp_terminal.gd` |

"PANES 96", "BugTrack Studio", "PaneMail", "Bug Sweeper", "MERIDIAN ERP/3", and "Flying Mugs" are fictional, original
homages to mid-90s software. No real operating-system names, logos, sounds, fonts, or trademarked
characters are used. The startup chord, error chime, and modem handshake are our own synthesis.

## PS1 office asset pack

Mr. Kowalski, Linda, Gary and Steve, plus the wall clocks, window blinds, TEAMWORK poster, Q3
SYNERGY whiteboard, plant, water cooler, filing cabinet, mug, paper stack and trash can, come from
the "PS1 90s Office" pack supplied by the project owner. It was generated procedurally by its
`make_ps1_office.py`, which is vendored with its FBX exports and textures in
`tools/blender/ps1_office_pack/`. `tools/blender/import_ps1_pack.py` rigs, animates and converts it
for the game. Dev, Priya and Frank are new designs built with the pack's builders and atlas
conventions, adapted in `tools/blender/build_pack_cast.py`.

## Tools

- **Godot Engine 4.7.2**: MIT License. https://godotengine.org/license
- **Blender 5.3** (asset generation only, not shipped): GPL. Files produced by Blender belong to
  their author.
- **numpy** (bundled with Blender, used by the tool scripts): BSD License.

## Third-party audio / art

None. Everything is original, so there are no CC0 or other third-party assets to attribute.

For the full Steam shipping audit (runtime deps, capsule provenance, follow-ups), see
`marketing/LICENSE_AUDIT.md`.
