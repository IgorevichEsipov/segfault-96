"""Regenerates every 3D asset and texture.
Run:  blender -b --python-exit-code 1 -P tools/blender/build_all.py
Order: textures -> office architecture -> props -> characters. Prints a triangle budget report."""
import os, sys, runpy
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

for script in ("make_textures.py", "build_office.py", "build_props.py", "build_characters.py",
               "import_ps1_pack.py", "render_portraits.py"):
    print("\n######## running", script)
    sys.argv = [sys.argv[0]]  # no per-script filters
    runpy.run_path(os.path.join(HERE, script), run_name="__main__")
print("\nAll assets rebuilt.")
