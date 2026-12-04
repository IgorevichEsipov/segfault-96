# SEGFAULT '96

A PS1-style (1996) comedy about an overworked developer in a 90s office. Walk the floor
collecting power-ups and hints, dodge your boss Mr. Kowalski, then sit at your CRT and fix
the bug in a fake 90s desktop before the 5:00 PM deadline.

Vertical slice: **3 playable levels** (off-by-one, null pointer, Y2K) out of an 8-level design
(`data/levels/roadmap.json`).

## Requirements

| Tool | Version used | Needed for |
|---|---|---|
| Godot (standard, GDScript) | 4.7.2 | running / exporting the game |
| Blender | 5.3 | regenerating 3D assets, textures, portraits, audio (uses its bundled Python + numpy + `aud`) |

No other dependencies. All generated assets are committed, so you only need Blender to *change* them.

## Run

```bash
godot --path .
```

Or open `project.godot` in the Godot editor and press F5. The window opens at 1280x960 (640x480
UI, 320x240 3D, integer-scaled).

## Controls (remappable in Options > Controls)

| Action | Keyboard | Gamepad (PS layout) |
|---|---|---|
| Move | WASD / arrows | Left stick / D-pad |
| Run (louder, uses stamina) | Shift | Square |
| Interact / talk / hide / sit | E, Space, Enter | Cross |
| Stand up from the CRT / back | Q | Circle |
| Pager map | Tab (hold) | Triangle |
| Pause | Esc, P | Start |

At the CRT you use the mouse (or the left stick drives a virtual cursor; Cross clicks).
In BugTrack Studio: click a line to select it, click the gutter or F9 for a breakpoint, F5 run,
F10 step, Enter/double-click to edit, F7 compile, then Submit.

## How a level plays

1. A coworker calls with the bug ticket (also in your Inbox).
2. Roam the office: talk to Linda (boss intel), Gary (real hints), Priya (help that may backfire),
   Frank (war stories plus hints), and the vending machine. Grab power-ups.
3. Sit at your desk and debug: run, step, watch variables, edit, and compile. Wrong fixes cost
   20 s and show an "illegal operation" dialog.
4. Avoid Mr. Kowalski. He has a vision cone that cubicle walls block, and he hears running and
   coughing. Getting caught costs 45 s, earns a rant, and adds an "Impossible Task" you must
   answer by email before submitting. Three catches ends the run (Performance Review BSOD).
   Breaking line of sight after he's noticed you counts as a dodge (+15 s). Hide spots: under
   empty desks, behind plants, in the supply closet, and in the bathroom stall.
5. Submit for a graded report card (time, wrong builds, hacks, bonus bugs, strikes, dodges).

Boss escalation: level 2 adds desk-phone check-ins, and level 3 adds surprise meetings.

Power-ups: cigarette (patio only; Nicotine Focus gives clearer hints and faster debugging but
costs Lungs and max stamina, and makes you cough), coffee (speed, then jitters), vending snack
(stamina), floppy (undo a penalty or unlock a hint), book stack (+1 hint level, permanent),
rubber duck (highlights the suspicious lines), headphones (boss notices you less), and pager
(boss on the minimap).

## Project layout

```
assets/models     GLB models (generated)       assets/textures  64-128 px textures (generated)
assets/fonts      pixel fonts (generated)       assets/portraits pre-rendered dialog portraits
audio/music       lounge + tense loops (gen.)   audio/sfx        all sound effects (generated)
data/             office_layout.json (shared by Blender + Godot), dialog.json, levels/*.json
scenes/main.tscn  entry scene                   shaders/         PS1 surface shader, post pass, scanlines
scripts/          autoload/ office/ crt/ ui/ ps1/
tools/blender     asset scripts                 tools/audio      music/SFX synthesis
tools/font        pixel font generator          tools/test       automated play-tests
```

## Regenerating assets

```bash
blender -b --python-exit-code 1 -P tools/blender/build_all.py
```

```bash
blender -b -P tools/blender/render_portraits.py
```

```bash
blender -b -P tools/audio/make_audio.py
```

```bash
blender -b -P tools/font/make_font.py
```

`build_all.py` runs textures, office architecture (from `data/office_layout.json`, with baked
vertex lighting), props, and rigged characters, then prints a triangle-budget report
(characters up to 1,500 (currently 916-1,068), props under 200). Characters come from
`tools/blender/human_body.py`: one continuous, smoothly skinned mesh per person (lofted torso,
tapered limbs with weight-blended joints, shaped head, hair shell) plus a painted 64x64 face
texture (`assets/textures/face_*.png`), the way PS1-era games did faces. `palette.py` holds the master 15-bit palette; run it on its
own to re-apply the palette to every prop and character GLB. After regenerating, open the project
in Godot once (or run `godot --headless --path . --import`) to reimport.

## PS1 pipeline

- 3D renders into a 320x240 SubViewport, upscaled with nearest-neighbour and integer scaling.
- `shaders/ps1.gdshader`: vertex snapping to the 320x240 grid (the wobble, adjustable in Options),
  affine texture mapping, per-vertex Gouraud lighting multiplied by baked vertex colours,
  per-vertex fog, and nearest textures with no normal maps.
- `shaders/post.gdshader`: 15-bit colour with a 4x4 Bayer dither. There is an optional
  scanline overlay.
- Short fog and draw distance, with fixed and rail cameras per room (camera-relative or tank
  controls).

## Automated tests

Each milestone has a scripted play-test that drives the real game and saves screenshots to
`tools/test/out/`:

```bash
powershell -File tools/test/run_test.ps1 m7
```

Available tests: `m1` (walk, cameras, FPS), `m3` (CRT debugging), `m4` (stealth), `m5` (dialog,
power-ups, HUD), `m6` (audio), `m7` (plays all 3 levels), `pause`, `anims` (animation contact
sheets), and `cast` (character line-up and face close-ups). Set `GODOT` to your Godot console executable first. Tests never touch your save file.

## Save data

Saved to `user://segfault96_save.json` (on Windows: `%APPDATA%\Godot\app_userdata\SEGFAULT '96\`).
It stores settings, key bindings, unlocked levels, book bonuses, best ratings, and NPC reputation.
Progress is saved per level (on completion), not mid-level.

## Exporting a Windows build

Install the Godot 4.7.2 export templates (Editor > Manage Export Templates), add a
"Windows Desktop" preset, then use Project > Export.

## Known issues / cut scope

- The photocopier hide-and-seek bonus mini-game was cut to keep the core loop solid.
- Levels 4-8 are design stubs only (`data/levels/roadmap.json`).
- The boss uses a hand-authored waypoint graph (no navmesh). In rare cases he may skip a
  blocked waypoint.
- The muffled music is a live low-pass filter rather than a separate render.
- Gamepad cursor on the CRT moves the OS pointer, so it needs the game window to be focused.
