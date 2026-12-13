# SEGFAULT '96

A PS1-style (1996) comedy about an overworked developer in a 90s office.

**The loop, in one line:** walk the floor for a hint → sit at your CRT → fix the bug →
don't get caught by Mr. Kowalski before 5:00 PM. Everything else (coffee, smokes, career
skills, the Thursday ERP gag) is optional seasoning, not required reading.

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
| Special ability | F | L1 |
| Pause | Esc, P | Start |

At the CRT you use the mouse (or the left stick drives a virtual cursor; Cross clicks).
In BugTrack Studio: click a line to select it, click the gutter or F9 for a breakpoint, F5 run,
F10 step, Enter/double-click to edit, F7 compile, then Submit.

## How a workday plays

1. 9:00 AM. A coworker calls with the bug ticket (also in your Inbox). The in-game clock runs
   to the 5:00 PM deadline: about 15 real minutes on Normal (Options > Workday length: Short ~9,
   Normal ~15, Relaxed ~22). Penalties move the clock forward.
2. Roam if you want a hint: Gary is reliable, Linda knows the boss's schedule, others are hit-or-miss.
   The HUD objective line tells you what matters right now.
3. Sit at your desk and debug in BugTrack: Run, fix the bad line, Compile, Submit. Wrong fixes cost
   20 s. Each day has a few tickets in a row; stand up anytime with Q / Circle.
4. Stay off Mr. Kowalski's radar. Cubicle walls block his vision cone; running and coughing don't.
   Hide under desks, behind plants, in the closet or the stall. His **patience** meter only shows
   when he's annoyed (Calm is silent). Caught → defend yourself once; empty patience → Performance
   Review (BSOD).
5. Submit for a graded report card.

## Developers and difficulty

**Start New Game** opens a character select. Each developer has four stats (1-5) that change how the
week plays, their own way of talking back when Mr. Kowalski catches them, their own wording at
coworker conversations, and some options only they get (`data/characters.json`, `scripts/hero.gd`).

| Developer | Debug | Hacking | Charisma | Stealth | Plays like |
|---|---|---|---|---|---|
| Terry | 3 | 3 | 3 | 3 | The default developer: the original all-rounder |
| Chang | 5 | 2 | 1 | 3 | Fastest debugger, +1 hint level, cheaper bad builds; talk-backs only work if he fixed something |
| Vlad | 3 | 5 | 2 | 4 | ERP hack from Career Level 3, bigger payouts, less audit risk; risky, threatening talk-backs |
| Brad | 3 | 1 | 5 | 2 | Talk-backs nearly always land, faster patience recovery, coworkers give more; loud, bad at the ERP |
| Dameon | 5 | 5 | 2 | 5 | Unlockable. Elite at everything except manners (mature language) |
| ??? | | | | | Reserved for a future update |

Every developer also has a **special ability** (press F / L1; limited uses per day), a **weakness**
that is always on, and their own **vice**. A craving meter (HUD, bottom right) fills during the day.
Feed the vice and you get a short bonus. Ignore it and withdrawal kicks in until you do (`scripts/office/hero_kit.gd`).

| Developer | Ability | Weakness | Vice (how to feed it) | Withdrawal |
|---|---|---|---|---|
| Terry | Look Busy (x2): wipes suspicion, +patience | Caffeine-Dependent | Coffee (sip at desk / break room) | Walks and debugs slower |
| Chang | Deep Focus (x2, at the PC): 3x faster for 30 s | Socially Awkward: talking costs 10 s | Handheld gaming (a few seconds of Bug Sweeper) | One hint level fewer |
| Vlad | Kill Switch (x1): lights out, the boss is blind for 15 s | Intimidating: coworkers help less | Cigarettes (patio) | Louder, easier to spot |
| Brad | Water Cooler Moment (x2): traps a nearby boss for 15 s | Loud: footsteps carry further | Schmoozing (talk to a coworker) | Boss patience stops recovering |
| Dameon | God Mode (x1, at the PC): types the fix and compiles | No Filter: catches cost 50% more patience | Junk food (vending machine) | Swears out loud; the boss hears |

**Clocking in.** Every workday starts in the lobby: the time clock ticks toward 9:00:00 and you punch
your card yourself (E / Cross). In the last three seconds before nine is **perfect timing** (+10 XP).
Earlier is fine. After nine is **late**, and Mr. Kowalski starts the day 10 patience down. Then the
elevator crawls up to the 4th floor... *DING*. (Esc skips it.)

**Headphones** play the developer's own walkman track, an original 90s-genre loop with a joke band
(`audio/walkman/`, synthesized by `tools/audio/make_walkman.py`; no real songs or melodies are used):

| Developer | Genre | Now playing |
|---|---|---|
| Terry | Grunge | Static Pilots - "Monday (Unplugged From Life)" |
| Chang | G-funk hip-hop | MC Stack Trace - "Segfault Boulevard" |
| Vlad | Country | Hank Payroll & The Overtime Boys - "My Truck Got Laid Off" |
| Brad | Boy-band pop | 4Ever Synergy - "Girl, You're My Quarterly Report" (he sings along: no stealth bonus) |
| Dameon | Power ballad | Celestine Moonbeam - "Hold Me Like A Floppy Disk" |

**Dameon** unlocks permanently once you finish a week with three or more days rated A or better.

**Difficulty** (chosen at Start New Game): Intern (longer days, sleepier boss, more patience), Developer
(as intended), Crunch Time, and Death March (shorter days, sharper eyes, a short fuse, and he jogs).

Quick start for testing: `godot --path . -- --hero=vlad --difficulty=crunch`. To run the per-character
test, use `--autotest=heroes --hero=<id>`.

## Desktop games (on your work PC)

Slacking off at the CRT is half the fun, until Mr. Kowalski walks past.

- **Corporate Ladder Pinball** (an original table). Climb Intern > Junior > Dev > Senior > Lead > VP > CEO
  by knocking down the **B-U-G-S** targets or riding the **Elevator** ramp four floors. Lighting all
  of **9 / TO / 5** raises the bonus multiplier, the **Coffee Break** saucer holds the ball and pays
  out, and the coffee-mug pop bumpers are everywhere. Flippers: Z / X, Left / Right, or the mouse
  buttons. Plunger: hold Space. The table is modelled and rendered in Blender
  (`tools/blender/build_pinball_table.py`) from `data/pinball_table.json`, the same layout the
  physics uses, so the art and the collisions always match.
- **STACK OVERFLOW** (an original falling-block puzzle). 3- and 5-cell code blocks (.C, .H, .BAS,
  .EXE, .DLL, .TXT) drop into an 8x16 build queue, and full rows compile. Red bug blocks mean a row
  needs compiling twice. Every 8 rows the deadline moves up. Arrows or WASD, Space to slam.
- **Bug Sweeper** and **PanePaint 95**.

```bash
blender -b --factory-startup -P tools/blender/build_pinball_table.py
```

## Modes, perks and replayability

- **Modes** (title screen): **Start New Game** (Monday to Friday, three tickets a day), **Quick Shift** (one
  generated bug, about 5 minutes), **Daily Standup** (today's puzzle, seeded by the date, so everyone
  gets the same one) and **Overtime** (after Friday: endless generated days, and the boss only gets
  faster).
- **Morning perks:** after clocking in (week and Overtime), pick one of three perks, such as Ergonomic
  Chair, Sticky Notes, Box of Floppies or Double Espresso. They stack all week, and some unlock through
  achievements (`data/perks.json`).
- **Runs:** on Crunch Time and Death March, getting fired ends the week and HR reclaims your perks.
  Achievements and unlocks stay.
- **Score and streak:** days are ranked S to F (S = 95+ and never caught). Closing tickets without
  getting caught builds a streak that multiplies the day's XP and score (shown on the HUD). Best
  ranks are kept per developer.
- **Office events:** one random event a day (two on Death March): pizza party, fire drill, printer jam,
  CEO visit, broken AC, brownout, mandatory fun, network down or donut day. Each bends the rules for
  a while (`data/events.json`).
- **Generated bugs:** `scripts/bug_gen.gd` builds new tickets from five classic bug families
  (off-by-one, overwritten total, integer division, stuck loop, backwards comparison) with random
  data and senders.
- **Achievements:** 32 of them, some hidden (`data/achievements.json`, Start > Achievements),
  plus five **golden rubber ducks** hidden around the office, one a day.
- **More to say:** bigger bark pools, coworkers greet each developer differently, and more boss
  lines (`data/banter.json`).
- **Juice:** confetti and a BUILD SUCCESSFUL banner when a build goes green, a red flash when
  you're caught, and the boss's footsteps are positional, so you hear him coming.
- **...and once you've finished a week**, replays on harder difficulties get a little strange.
  Some people in this office are starting to notice that it's always 1996.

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

**The basement.** Everyone mentions Level B. The elevator only goes to 4. Gather clues from Earl,
Linda, Gary, Frank, the supply closet, security mail, and an ERP PROBE. Different developers open
different doors (social, stealth, hack, analysis). From Thursday, with enough clues, the elevator
service panel accepts a year. (Spoilers: `data/basement.json`.)

**Vices (optional).** Coffee at the desk (C / R1) is a clean speed boost for the first couple of
cups; overdo it (3+) and you get the jitters. Cigarettes are patio-only: flat lungs cost, 40 s of
Nicotine Focus. Chain three and you'll cough loud enough for the boss. Lungs recover between smokes.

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
assets/
  models/       runtime GLBs (office, props, char_*.glb) — generated
  textures/     64–128 px PS1 textures (pack_* atlases + world mats) — generated
  fonts/        pixel UI fonts — generated
  portraits/    dialog busts (name.png only) — generated
audio/
  music/        lounge, title, pinball themes (.ogg)
  sfx/          UI + world SFX (.ogg)
  walkman/      headphone tracks (.ogg)
data/           days, dialog, characters, office_layout, levels/
scenes/         main.tscn (entry)
scripts/
  autoload/     Game, Audio, Controls…
  office/       3D floor, boss, ERP, world
  crt/          PANES 96 desktop apps (BugTrack, pinball, paint…)
  ui/           HUD, dialog, WinTheme
  ps1/          material / model helpers
  tools/        Godot-side marketing helpers (cover art, trailer cards)
shaders/        PS1 surface, post, scanlines, glitch
marketing/      Steam capsules, screenshots, final trailer (not shipped in game .pck)
tools/          build scripts (.gdignore — never imported by Godot)
  blender/      regenerate GLBs + textures (+ vendored ps1_office_pack/)
  audio/        synthesize music/SFX → ogg
  build/        Windows export + installer
  marketing/    Steam pack publisher
  test/         automated play-tests
build/          local Windows exe + installer (gitignored)
```

Characters use the pack-style pipeline (`import_ps1_pack.py` + `build_pack_cast.py`). The old
`human_body` / `build_characters` lofted-mesh path was removed.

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
blender -b -P tools/audio/make_walkman.py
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
trash can. Terry (`char_dev`), Priya and Frank are built in the same pack style by `tools/blender/build_pack_cast.py`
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

### Low-end / Options > Graphics

- **Low**: 30 FPS cap, scanlines/dither/particles off, CRT desk monitor idles (~3 Hz) while you walk,
  3D world freezes while you are at the desktop, distant NPC animations culled.
- **Medium** (default): 60 FPS, scanlines + dither on, desk refreshes ~6 Hz when not seated.
- **High**: live dual viewports (desk always updating), full FX.

Toggles for scanlines, dither, and particles can still be flipped individually after picking a preset.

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

## Steam store art

`marketing/steam/` holds the full Steam capsule set, rendered by the game itself (same PS1 shader,
vertex snapping and 15-bit dither) from the real office scene: Terry at his CRT, Mr. Kowalski ranting
behind him, and the pixel-font logo.

| File | Size | Steam slot |
|---|---|---|
| `header_capsule.png` | 920x430 | Header capsule |
| `small_capsule.png` | 462x174 | Small capsule |
| `main_capsule.png` | 1232x706 | Main capsule |
| `vertical_capsule.png` | 748x896 | Vertical capsule |
| `library_capsule.png` | 600x900 | Library capsule |
| `library_hero.png` | 3840x1240 | Library hero (no text, per Steam rules) |
| `library_logo.png` | 1280x720 | Library logo (transparent) |
| `page_background.png` | 1438x810 | Store page background |

Regenerate them (camera framing, logo placement and sizes live in `scripts/tools/cover_art.gd`):

```bash
godot --path . -- --start=cover
```

Add `--only=main_capsule` to render a single one. The CRT shows `marketing/steam/src/crt_screen.png`.

`marketing/screenshots/` has 13 gameplay screenshots at 1280x960 (nearest-neighbour from native captures), plus letterboxed 1920x1080 copies in `marketing/screenshots/steam_1080/`. The `gallery` autotest stages stealth, hide, desk, break room, basement panel and dialog shots.

`marketing/trailer/SEGFAULT96_Steam_Trailer.mp4` is a ~27 s atmospheric teaser (1080p): in-engine mood footage, original trailer theme + deadpan VO, no systems spoilers. Work clips/VO live in `marketing/trailer/_work/` (gitignored). Research notes and VO script: `marketing/TRAILER_NOTES_90s.md`. Title screen plays `audio/music/title_theme.ogg`. Rebuild store pack with:

```bash
powershell -File tools/marketing/publish_steam_pack.ps1
```

License / third-party audit: `marketing/LICENSE_AUDIT.md` (and `CREDITS.md`).

## Save data

Saved to `user://segfault96_save.json` (on Windows: `%APPDATA%\Godot\app_userdata\SEGFAULT '96\`).
It stores settings, key bindings, unlocked levels, book bonuses, best ratings, NPC reputation,
career XP and skills, side-quest fragments, and the ERP retirement fund and audit risk.
Progress is saved at the end of each workday, not mid-day; Continue resumes on the next day.

## Installing on Windows (beta testers)

1. Download `SEGFAULT96-<version>-Setup.exe` (from the GitHub **Releases** page, or wherever the
   build was shared with you).
2. Run it. If Windows shows **"Windows protected your PC"**, click **More info** and then **Run anyway**.
   This happens while the build isn't code-signed (see [docs/SIGNING.md](docs/SIGNING.md)), so
   SmartScreen doesn't recognise it.
3. Click through the installer. No admin rights are needed: it installs to
   `%LOCALAPPDATA%\Programs\SEGFAULT 96`, adds a Start-menu entry, and can add a desktop shortcut.
4. Launch **SEGFAULT '96**, choose **Start New Game**, pick a developer and a difficulty, and clock in.

Requirements: 64-bit Windows 10 or 11, and a graphics card with OpenGL 3.3 (anything from the last
ten years). Keyboard and mouse, or a gamepad.

**Uninstall:** Settings > Apps > Installed apps > SEGFAULT '96 > Uninstall (your save is kept, see below).

### Reporting bugs

Open an issue on GitHub with the **Beta bug report** template, or send the same details another way:

- the build number (bottom right of the title screen, e.g. `BETA BUILD 0.9.0-beta`)
- the developer, difficulty and day you were on
- what happened, what you expected, and how to make it happen again
- a screenshot (Win+Shift+S) and the log file:
  `%APPDATA%\Godot\app_userdata\SEGFAULT '96\logs\godot.log` (paste it into the File Explorer address bar)

Your save is `%APPDATA%\Godot\app_userdata\SEGFAULT '96\segfault96_save.json`. Delete it to start completely fresh.
Note that one unlockable developer uses a lot of mature language.

## macOS (beta testers)

1. Unzip `SEGFAULT96-<version>-macOS.zip` and drag **SEGFAULT '96.app** into Applications.
2. **First launch:** right-click (Control-click) the app, then **Open**, then **Open**. The beta isn't
   notarized by Apple yet. After the first time it opens normally.
3. If macOS says the app **"is damaged and can't be opened"**, run this in Terminal, then open it again:

```bash
xattr -dr com.apple.quarantine "/Applications/SEGFAULT '96.app"
```

It's a universal app (Apple Silicon and Intel; macOS 11+ on Apple Silicon, 10.13+ on Intel). Logs and saves
live in `~/Library/Application Support/Godot/app_userdata/SEGFAULT '96/`.

## Building the shipping folders

**Windows:** `release/SEGFAULT96-<version>/` holds the installer, a portable copy and zip, the readme,
the credits and SHA-256 checksums.

```bash
powershell -File tools/build/build_windows.ps1
```

**macOS** (built from Windows): `release/SEGFAULT96-<version>-macOS/` holds a universal
`SEGFAULT '96.app` (zipped), the Mac readme, the credits and checksums. This needs the Godot 4.7.2
macOS export template. By default the app is ad-hoc signed, so Mac testers need the right-click > Open
step above. With an Apple Developer ID configured, it is signed and notarized instead (see below).

```bash
powershell -File tools/build/build_macos.ps1
```

Both builds take their version from `config/version` in `project.godot`. `build/` and `release/` are
git-ignored, so attach the files to a GitHub Release instead.

### Code signing (no more "unknown app" warnings)

Windows SmartScreen and macOS Gatekeeper warn about apps that aren't **code-signed**. Signing needs
certificates tied to the developer's identity: Microsoft Artifact Signing or a CA certificate for
Windows, and an Apple Developer ID ($99/year) for macOS. **[docs/SIGNING.md](docs/SIGNING.md)**
explains how to get each one. Put the settings in `tools/build/signing.local.ps1` (git-ignored; start
from `tools/build/signing.example.ps1`). After that, both build scripts sign automatically:

- **Windows:** the game exe, `Setup.exe` and the uninstaller (SHA-256, timestamped).
- **macOS:** Developer ID signing with hardened runtime, plus Apple notarization through rcodesign,
  all from Windows.

Without these settings the builds still work, and each script prints a warning that signing is off.

## Building the Windows installer

Needs Godot 4.7.2 with its export templates (in the editor: Editor > Manage Export Templates >
Download) and Inno Setup 6 (`winget install JRSoftware.InnoSetup`). Then:

```bash
powershell -File tools/build/build_windows.ps1
```

This exports `build/windows/SEGFAULT96.exe` (one file with all game data embedded, using the
"Windows Desktop" preset in `export_presets.cfg`) and wraps it in
`build/installer/SEGFAULT96-<version>-Setup.exe` (`tools/installer/segfault96.iss`). The version
comes from `config/version` in `project.godot`. Bump it for every build you send to testers.
`build/` is git-ignored: attach the Setup.exe to a GitHub Release instead of committing it.

## Known issues / cut scope

- The photocopier hide-and-seek bonus mini-game was cut to keep the core loop solid.
- Next week (days 6-8) is design stubs only (`data/levels/roadmap.json`).
- The boss uses a hand-authored waypoint graph (no navmesh). In rare cases he may skip a
  blocked waypoint.
- The muffled music is a live low-pass filter rather than a separate render.
- Gamepad cursor on the CRT moves the OS pointer, so it needs the game window to be focused.
