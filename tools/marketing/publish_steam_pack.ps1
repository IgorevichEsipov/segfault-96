# Capture Steam store screenshots, refresh capsules, assemble trailer, write license audit.
# Usage: powershell -File tools/marketing/publish_steam_pack.ps1
param(
	[string]$Godot = $env:GODOT,
	[switch]$SkipCapture,
	[switch]$SkipCover,
	[switch]$SkipTrailer
)
$ErrorActionPreference = "Stop"
$root = Resolve-Path "$PSScriptRoot/../.."
if (-not $Godot) { $Godot = (Get-Command godot -ErrorAction SilentlyContinue).Source }
if (-not $Godot) { Write-Error "Set GODOT to your Godot 4 console executable"; exit 1 }

$env:Path = [System.Environment]::GetEnvironmentVariable("Path","Machine") + ";" + [System.Environment]::GetEnvironmentVariable("Path","User")
$out = Join-Path $root "tools\test\out"
$shots = Join-Path $root "marketing\screenshots"
$steam = Join-Path $root "marketing\steam"
$trailerDir = Join-Path $root "marketing\trailer"
New-Item -ItemType Directory -Force -Path $out, $shots, $steam, $trailerDir | Out-Null

function Invoke-GodotShot([string]$Start, [string]$Name, [string]$Delay = "1.4") {
	Write-Host "[shot] $Name ($Start)"
	& $Godot --path $root -- "--start=$Start" "--shot=$Name" "--shot_delay=$Delay" 2>&1 |
		Select-String '\[test\]|\[cover\]|SCRIPT ERROR|ERROR:' | ForEach-Object { $_ }
}

function Invoke-Autotest([string]$Name) {
	Write-Host "[test] $Name"
	& $Godot --path $root -- "--autotest=$Name" 2>&1 |
		Select-String '\[test\]|SCRIPT ERROR|ERROR:' | ForEach-Object { $_ }
}

if (-not $SkipCapture) {
	# Menu / report / BSOD via --shot=
	Invoke-GodotShot "title" "steam_title" "1.6"
	Invoke-GodotShot "report" "steam_report" "1.2"
	Invoke-GodotShot "bsod" "steam_fired" "1.2"
	Invoke-Autotest "gallery"
	Invoke-Autotest "m3"
	Invoke-Autotest "m4"
	Invoke-Autotest "m5"
	Invoke-Autotest "vices"
	Invoke-Autotest "audit"
}

# Curated Steam screenshot set (1280x960 gameplay captures)
$map = [ordered]@{
	"01_title_screen.png"             = "steam_title.png"
	"02_sneaking_past_the_boss.png"   = "gallery_stealth.png"
	"03_coworker_dialog.png"          = @("gallery_dialog.png", "m5_dialog_choices.png", "m5_dialog_gary.png")
	"04_debugging_in_bugtrack.png"    = @("m3_breakpoint.png", "m3_editor.png", "m3_desktop.png")
	"05_hard_at_work.png"             = @("gallery_desk.png", "m3_pushin.png", "m3_at_desk_prompt.png")
	"06_break_room.png"               = @("gallery_break_room.png", "m5_hud_pager.png")
	"07_caught.png"                   = @("m4_spotted.png", "gallery_stealth.png")
	"08_smoke_break_on_the_patio.png" = @("m5_smoking.png", "vices_chain3.png", "m5_after_smoke.png")
	"09_erp_hack.png"                 = @("vices_erp_siphon.png", "vices_erp.png")
	"10_daily_review.png"             = @("steam_report.png", "vices_report.png", "m7_l1_report.png")
	"11_fired.png"                    = @("steam_fired.png", "audit_bsod.png")
	"12_hiding_from_the_boss.png"     = @("gallery_hide.png", "m4_hidden.png")
	"13_basement_year_panel.png"      = "gallery_basement_panel.png"
}

foreach ($dest in $map.Keys) {
	$candidates = @($map[$dest])
	$src = $null
	foreach ($c in $candidates) {
		$p = Join-Path $out $c
		if (Test-Path $p) { $src = $p; break }
	}
	if ($src) {
		Copy-Item -Force $src (Join-Path $shots $dest)
		Write-Host "[screenshots] $dest <- $(Split-Path $src -Leaf)"
	} else {
		Write-Warning "missing source for $dest (looked for $($candidates -join ', '))"
	}
}

if (-not $SkipCover) {
	Write-Host "[cover] regenerating Steam capsules"
	& $Godot --path $root -- "--start=cover" 2>&1 |
		Select-String '\[cover\]|SCRIPT ERROR|ERROR:' | ForEach-Object { $_ }
}

if (-not $SkipTrailer) {
	$ffmpeg = (Get-Command ffmpeg -ErrorAction SilentlyContinue).Source
	if (-not $ffmpeg) { Write-Error "ffmpeg not on PATH"; exit 1 }

	# Work in %TEMP% — project path has an apostrophe that breaks ffmpeg concat demuxer quoting.
	$work = Join-Path $env:TEMP "sf96_trailer"
	Remove-Item -Recurse -Force $work -ErrorAction SilentlyContinue
	New-Item -ItemType Directory -Force -Path $work | Out-Null

	$seq = @(
		@{ File = "01_title_screen.png";             Dur = 3.2 },
		@{ File = "05_hard_at_work.png";              Dur = 3.0 },
		@{ File = "04_debugging_in_bugtrack.png";     Dur = 3.4 },
		@{ File = "02_sneaking_past_the_boss.png";    Dur = 3.0 },
		@{ File = "12_hiding_from_the_boss.png";      Dur = 2.8 },
		@{ File = "03_coworker_dialog.png";           Dur = 3.0 },
		@{ File = "08_smoke_break_on_the_patio.png";  Dur = 2.6 },
		@{ File = "09_erp_hack.png";                  Dur = 3.0 },
		@{ File = "13_basement_year_panel.png";       Dur = 3.0 },
		@{ File = "07_caught.png";                    Dur = 2.6 },
		@{ File = "10_daily_review.png";              Dur = 2.8 },
		@{ File = "11_fired.png";                     Dur = 2.4 }
	)

	$hi = Join-Path $shots "steam_1080"
	$lines = New-Object System.Collections.Generic.List[string]
	$i = 0
	foreach ($s in $seq) {
		$src = Join-Path $hi $s.File
		if (-not (Test-Path $src)) { $src = Join-Path $shots $s.File }
		if (-not (Test-Path $src)) { Write-Warning "trailer skip missing $($s.File)"; continue }
		$i++
		$local = Join-Path $work ("frame_{0:D2}.png" -f $i)
		Copy-Item -Force $src $local
		$lines.Add(("file 'frame_{0:D2}.png'" -f $i))
		$lines.Add("duration $($s.Dur)")
	}
	if ($i -eq 0) { Write-Error "no trailer frames"; exit 1 }
	$lines.Add(("file 'frame_{0:D2}.png'" -f $i))
	$lines | Set-Content -Encoding ascii (Join-Path $work "concat.txt")

	Copy-Item -Force (Join-Path $steam "main_capsule.png") (Join-Path $work "main_capsule.png")
	Copy-Item -Force (Join-Path $root "audio\music\lounge.ogg") (Join-Path $work "lounge.ogg")

	Push-Location $work
	try {
		& $ffmpeg -y -loglevel error -i main_capsule.png -vf "scale=1680:-1:flags=neighbor,pad=1920:1080:(ow-iw)/2:(oh-ih)/2:black,drawtext=fontfile=C\\:/Windows/Fonts/arialbd.ttf:text='FIX THE BUG.  DODGE THE BOSS.  CLOCK OUT.':fontcolor=0x78FFB4:fontsize=34:x=(w-text_w)/2:y=h-78:shadowcolor=black:shadowx=2:shadowy=2" -frames:v 1 end_card.png
		& $ffmpeg -y -loglevel error -f concat -safe 0 -i concat.txt -vf "scale=1920:1080:force_original_aspect_ratio=decrease:flags=neighbor,pad=1920:1080:(ow-iw)/2:(oh-ih)/2:black,fps=30,format=yuv420p" -c:v libx264 -preset medium -crf 18 -pix_fmt yuv420p -an body.mp4
		& $ffmpeg -y -loglevel error -loop 1 -i end_card.png -t 4.5 -vf "fps=30,format=yuv420p" -c:v libx264 -preset medium -crf 18 -pix_fmt yuv420p -an end.mp4
		"file 'body.mp4'`nfile 'end.mp4'" | Set-Content -Encoding ascii join.txt
		& $ffmpeg -y -loglevel error -f concat -safe 0 -i join.txt -c copy joined.mp4
		& $ffmpeg -y -loglevel error -i joined.mp4 -i lounge.ogg -filter_complex "[1:a]afade=t=in:st=0:d=1.2,afade=t=out:st=34:d=4,volume=0.72[a]" -map 0:v -map "[a]" -c:v copy -c:a aac -b:a 192k -shortest -movflags +faststart SEGFAULT96_Steam_Trailer.mp4
		Copy-Item -Force end_card.png (Join-Path $trailerDir "end_card.png")
		Copy-Item -Force SEGFAULT96_Steam_Trailer.mp4 (Join-Path $trailerDir "SEGFAULT96_Steam_Trailer.mp4")
	} finally {
		Pop-Location
	}

	$trailer = Join-Path $trailerDir "SEGFAULT96_Steam_Trailer.mp4"
	Write-Host "[trailer] wrote $trailer"
	ffprobe -v error -show_entries format=duration,size -of default=nw=1 $trailer
}

Write-Host "[done] Steam pack ready under marketing/"
