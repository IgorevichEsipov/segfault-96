# SEGFAULT '96

A PS1-style (1996) comedy about an overworked developer in a 90s office. Walk the floor
collecting power-ups and hints, dodge your boss Mr. Kowalski, then sit at your CRT and fix
the bug in a fake 90s desktop before the 5:00 PM deadline.

**One work week, Monday to Friday, 9 to 5.** Each workday is one bug (Mon off-by-one, Tue null
pointer, Wed Y2K, Thu memory leak, Fri race condition), with the boss getting harder as the week
wears on, a light RPG career progression, and a hidden side quest. Next week (days 6-8) is
designed in `data/levels/roadmap.json`.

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
| Sip coffee (at your desk) | C | R1 |
| Pause | Esc, P | Start |

At the CRT you use the mouse (or the left stick drives a virtual cursor; Cross clicks).
In BugTrack Studio: click a line to select it, click the gutter or F9 for a breakpoint, F5 run,
F10 step, Enter/double-click to edit, F7 compile, then Submit.

## How a workday plays

1. 9:00 AM. A coworker calls with the bug ticket (also in your Inbox). The in-game clock runs
   to the 5:00 PM deadline: about 15 real minutes on Normal (Options > Workday length: Short ~9,
   Normal ~15, Relaxed ~22). Penalties move the clock forward.
2. Roam the office: talk to Linda (boss intel), Gary (real hints), Priya (help that may backfire),
   Frank (war stories plus hints), and the vending machine. Grab power-ups.
3. Sit at your desk and debug: run, step, watch variables, edit, and compile. Wrong fixes cost
   20 s and show an "illegal operation" dialog. Each day has three tickets: when you submit one,
   the next arrives in BugTrack and your Inbox. Press Q (Circle) or the taskbar's Stand Up button
   to leave your desk at any time.
   Each day also has its own drama (`data/days.json`): intercom announcements, emails, light
   flickers, the fax printing by itself, gossip, and the boss's scheduled meetings in the conference
   room (your window to slip out). Earl the janitor wanders the office and seems to know more than
   anyone else.
4. Avoid Mr. Kowalski. He has a vision cone that cubicle walls block, and he hears running and
   coughing. A "?" and a low sting warn you while his suspicion builds. Hide spots: under empty
   desks, behind plants, in the supply closet, and in the bathroom stall.
   **Manager patience** (HUD meter, tiers Calm > Irritated > Furious > Final Warning) replaces
   instant failure. Getting caught, bad builds and missed desk-phone calls cost patience; a
   green build, clean bonus fixes, answering his emails, dodges, and simply working at your desk
   win it back. When caught you get one line to defend yourself (an apology, a buzzword gamble,
   or claiming a fix, which only works if you actually made one). Furious makes him faster and
   reddens the screen edges; Final Warning brings an HR email. Patience at zero is the
   Performance Review (BSOD). Every catch still costs 20 s and adds an "Impossible Task" email.
5. Submit for a graded report card (time, wrong builds, hacks, bonus bugs, strikes, dodges).

**Difficulty ramp** (per-day `boss` block in `data/levels/levelN.json`, N = 1 Monday .. 5 Friday): shorter deadlines,
faster patrols with wider vision cones, more frequent elevator trips and interruptions, bigger
patience costs and slower patience regeneration. From Tuesday he makes desk-phone check-ins, from Wednesday
surprise meetings.

**Career progression** (`scripts/progress.gd`): each fix earns XP (the fix, bonus bugs, no hacks,
time to spare, remaining patience). XP brings promotions (Junior Developer ... Legend of the 4th
Floor), each worth a skill point to spend in CAREER.EXE on the desktop or from the report card:
Speed Reader, Pattern Recognition, Thick Skin, Quiet Sneakers and Tool Upgrades (3 ranks each).

**Something else.** Pay attention to the code. Sometimes it isn't quite what it was a second ago.
(Spoilers: `data/mystery.json`. Fragments, a hidden skill branch bought with Cipher points, and a
true ending on Friday.)

**Vices.** The break room machine pours you a coffee and fills your desk mug (3 cups). At the CRT,
press C (R1) or the taskbar's Sip button: faster runs, steps and compiles for 20 s, then the jitters
(your cursor shakes; five cups in a day and they last longer). The patio pack holds five cigarettes,
and you can only light up at the patio ashtray. Each one in a back-to-back chain stacks Nicotine Focus
(up to 75 s) but costs more Lungs (-20, -26, -32...). From the third in a row you get a coughing fit
the whole floor can hear. Low Lungs mean less stamina and coughing whenever you run.

**The ERP hack** (Thursday onward, Career Level 5 "Lead Developer"). The MERIDIAN ERP/3 terminal in
the server closet runs the 1971 payroll ledger. Run "micro-transaction" batches into a retirement
account: SKIM fractions of a cent, ROUND vendor invoices, or SIPHON the dormant ARCHIVE account (once
a day). Each batch raises audit risk, and repeat batches on the same day are noticed faster (Tool
Upgrades make your scripts tidier). SCRUB the audit log with a floppy disk to lower it. You stand at
the console in plain view of Mr. Kowalski. Today's transfers only clear when you submit the day's
last ticket. At 100% audit risk you're fired and the whole fund is seized. The fund appears on the
report card and on Friday's end screen, which tells you how your retirement turned out.

Power-ups: cigarettes (patio only; Nicotine Focus gives clearer hints and faster debugging but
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

`tools/` has a `.gdignore`, so Godot never imports the build scripts, the vendored PS1 office pack, or
the test screenshots (they stay out of the editor and out of exported builds).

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

**PS1 office pack.** `tools/blender/import_ps1_pack.py` imports the vendored asset pack in
`tools/blender/ps1_office_pack/` (generated by its own `make_ps1_office.py`). It rigs the pack's
unrigged characters onto the game skeleton (weights blended across elbow, knee, shoulder, hip and
waist rings), bakes the full animation set, and exports them as Mr. Kowalski (Boss), Linda
(Secretary), Gary (IT Guy) and Steve from Sales (Office Worker, a new NPC at the break-room water
cooler). It also splits the pack's office scene into props: wall clocks, window blinds, the TEAMWORK
poster, the Q3 SYNERGY whiteboard, a plant, a water cooler, a filing cabinet, a #1 mug, paper and a
trash can. Dev, Priya and Frank are built in the same pack style by `tools/blender/build_pack_cast.py`
(the pack's prism and box builders and atlas layout, adapted, with their own painted textures). They
go through the same rigging step, so the whole cast matches. `character_rig.py` holds the shared
skeleton and animation set.

`build_all.py` runs textures, office architecture (from `data/office_layout.json`, with baked
vertex lighting), props, and rigged characters, then prints a triangle-budget report
(characters up to 1,500, currently 443-547; props under 200). `palette.py` holds the master 15-bit palette; run it on its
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
sheets), `cast` (character line-up and face close-ups), `m8` (career progression, the
patience system and the hidden side quest), `days` (tickets, daily drama, meetings, Earl),
`vices` (desk coffee, chain smoking, the ERP hack, report card and ending) and `audit` (fired at
100% audit risk). `m7` plays the whole week. Set `GODOT` to your Godot console executable first. Tests never touch your save file.

## Save data

Saved to `user://segfault96_save.json` (on Windows: `%APPDATA%\Godot\app_userdata\SEGFAULT '96\`).
It stores settings, key bindings, unlocked levels, book bonuses, best ratings, NPC reputation,
career XP and skills, side-quest fragments, and the ERP retirement fund and audit risk.
Progress is saved at the end of each workday, not mid-day; Continue resumes on the next day.

## Exporting a Windows build

Install the Godot 4.7.2 export templates (Editor > Manage Export Templates), add a
"Windows Desktop" preset, then use Project > Export.

## Known issues / cut scope

- The photocopier hide-and-seek bonus mini-game was cut to keep the core loop solid.
- Next week (days 6-8) is design stubs only (`data/levels/roadmap.json`).
- The boss uses a hand-authored waypoint graph (no navmesh). In rare cases he may skip a
  blocked waypoint.
- The muffled music is a live low-pass filter rather than a separate render.
- Gamepad cursor on the CRT moves the OS pointer, so it needs the game window to be focused.
