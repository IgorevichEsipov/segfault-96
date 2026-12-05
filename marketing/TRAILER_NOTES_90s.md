# 90s Trailer Research → SEGFAULT '96 Teaser

## What worked in the era

| Reference | Lesson |
|---|---|
| **FF7 / Don LaFontaine spots** | Prestige movie-trailer VO (“In a world…”). Sell *cinematic mood*, not a feature list. |
| **PlayStation “Double Life” (1999)** | Withhold product until the last beat. Atmosphere + confession > tutorial footage. |
| **MediEvil demo-disc trailer** | Short on-screen captions (“Atmospheric 3D realms…”), FMV/gameplay interleaved, orchestral/haunting bed. |
| **Silent Hill E3 ’98** | Fog, industrial unease, score-led. Show the *world* without explaining systems. |
| **CD-ROM FMV ads (Seventh Guest, Dark Eye)** | Literary/deadpan narration + dissonant ambient music; presentation as multimedia experience. |

## Rules for this teaser

1. **Captivate, don’t teach.** No BugTrack walkthrough, no hide-spot tutorial, no ERP, no basement year, no endings.
2. **Mood first.** Cubicle fog, CRT glow, footsteps, a silhouette in a suit — corporate dread as comedy.
3. **Voice + score carry it.** Trailer theme (not elevator lounge). Deadpan VO. Title slam last.
4. **Captions, not HUD lectures.** Era-style phrases on black / over fog — not meter callouts.
5. **Length ~30–40s.** Demo-disc attention span.

## Spoiler blacklist (do not show)

- Elevator year panel / Level B / 1971
- ERP PROBE / SIPHON / retirement fund UI
- Full ticket solve / compile-submit loop explained
- BSOD / fired / report-card endings
- Mystery fragment dumps / ARCHIVE lore text

## Allowed tease

- Office volume, carpet, cubicles, fluorescent haze
- Developer at a CRT (glow / silhouette — not a debugging lesson)
- Boss as pressure (distant walk / rant silhouette)
- Brief coworker presence (no dialog tree)
- Title + tagline

## VO ↔ visual sync

Neural VO (Guy) lines are **timed to captions** (see `marketing/trailer/VO_SYNC.md`):

| Time | On-screen | Spoken |
|---|---|---|
| 0.25s | IN A CITY OF CUBICLES | “In a city of cubicles.” |
| 2.40s | nineteen ninety-six | “Nineteen ninety-six.” |
| 4.35s | ONE MAN. ONE BUILD. | “One man. One build.” |
| 7.50s | THE CODE NEVER SLEEPS | “The code never sleeps.” |
| 13.50s | AND THE BOSSES WANT BLOOD | “And the bosses want blood.” |
| 17.60s | TAKE A BREAK. THEY WON'T. | “Take a break. They won't.” |
| 20.40s | CLOCK OUT... IF YOU CAN | “Clock out… if you can.” |
| 22.60s | title card | “SEGFAULT ninety-six.” |

G-funk bed still sneaks under the montage; captions stay GTA loading-screen white/outline.

## Score brief

Cinematic pad + slow pulse (minor), distant Rhodes ghost of the lounge motif, rising tension into title sting. Separate from in-office lounge loops. Title screen gets a seamless loop variant.

## Folder layout

| Path | Contents |
|---|---|
| `marketing/trailer/` | Finals: `SEGFAULT96_Steam_Trailer.mp4`, `end_card.png`, `VO_SYNC.md` |
| `marketing/trailer/_work/` | ffmpeg clips, VO wav, concat lists (gitignored) |
| `audio/music/` | Runtime OGGs (`title_theme.ogg`, lounge loops) |
| `audio/music/_src/` | WAV intermediates from `make_trailer_theme.py` (gitignored) |
