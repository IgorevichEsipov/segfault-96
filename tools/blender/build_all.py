"""Regenerates every 3D asset and texture.
Run:  blender -b --python-exit-code 1 -P tools/blender/build_all.py
Order: textures -> office architecture -> props -> PS1 office pack (Kowalski, Linda, Gary, Steve +
props) -> the rest of the cast in the pack style (Dev, Priya, Frank) -> portraits. Prints a triangle
budget report. (build_characters.py / human_body.py hold the shared skeleton + animation set.)"""
import os, sys, runpy
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

for script in ("make_textures.py", "build_office.py", "build_props.py", "import_ps1_pack.py",
               "build_pack_cast.py", "render_portraits.py"):
    print("\n######## running", script)
    sys.argv = [sys.argv[0]]  # no per-script filters
    runpy.run_path(os.path.join(HERE, script), run_name="__main__")
print("\nAll assets rebuilt.")
