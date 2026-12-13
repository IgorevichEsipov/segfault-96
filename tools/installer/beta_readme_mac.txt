SEGFAULT '96 - BETA BUILD (macOS)
==================================

Thanks for testing! This is a beta: expect bugs, and please tell us about them.

INSTALL
  1. Unzip SEGFAULT96-<version>-macOS.zip and drag "SEGFAULT '96.app" into Applications.
  2. FIRST LAUNCH: right-click (or Control-click) the app > Open > Open.
     The beta isn't notarized by Apple yet, so a normal double-click shows
     "cannot be opened because Apple cannot check it for malicious software".
     After the first time, it opens normally.
  3. If macOS says the app "is damaged and can't be opened", open Terminal and run:
         xattr -dr com.apple.quarantine "/Applications/SEGFAULT '96.app"
     then open it again. (That only clears the "downloaded from the internet" flag.)

  Runs natively on Apple Silicon and Intel Macs (macOS 11 or newer on Apple Silicon,
  10.13 or newer on Intel).

HOW TO PLAY
  Start > Start New Game, pick a developer and a difficulty, and survive Monday to Friday, 9 to 5.
  Walk the office for hints, sit at your desk (E) and fix the bug in BugTrack,
  and don't let Mr. Kowalski catch you away from your desk.
  Modes: Start New Game, Quick Shift, Daily Standup, Overtime.
  On your work PC: Corporate Ladder Pinball, STACK OVERFLOW, Bug Sweeper, PanePaint 95.

CONTROLS (remappable in Options > Controls; gamepads work too)
  Move ............ WASD / arrows
  Run ............. Shift
  Interact / talk . E, Space, Return
  Stand up (PC) ... Q
  Special ability . F
  Sip coffee (PC) . C
  Pager map ....... Tab
  Pause ........... Esc, P

REPORTING A BUG
  Note the build number (bottom right of the title screen), your developer, difficulty and
  day, what happened, and attach the log file:
    ~/Library/Application Support/Godot/app_userdata/SEGFAULT '96/logs/godot.log
  (Finder > Go > Go to Folder..., paste that path)

YOUR SAVE
  ~/Library/Application Support/Godot/app_userdata/SEGFAULT '96/segfault96_save.json

Contains mature language (one of the unlockable developers swears a lot).