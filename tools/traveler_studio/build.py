"""Blender 5.3 background entry point. Does not overwrite the shipped assets."""
from pathlib import Path
import sys

import bpy

HERE = Path(__file__).resolve().parent
if not bpy.app.background or bpy.data.filepath:
    raise RuntimeError("Run in a fresh Blender background session with --factory-startup.")
for part in ("geometry", "portrait", "hair", "tailor", "actions", "studio", "stage"):
    script = HERE / (part + ".py")
    exec(compile(script.read_text(encoding="utf8"), str(script), "exec"))

WORK.mkdir(parents=True, exist_ok=True)
out = WORK / "rehearsal"
out.mkdir(exist_ok=True)
keys = ("m_slim", "m_med", "m_full", "f_slim", "f_med", "f_full")
args = sys.argv[sys.argv.index("--")+1:] if "--" in sys.argv else []
if "--all" in args:
    for category in ("faces", "hair", "outfits"):
        for index in range(20):
            module(category, index, out)
    for key in keys:
        bodyfile(key, out)
    for key in keys:
        body_source(out, key)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    SRC = out / "source"
else:
    SRC = ROOT / "assets/travelers/source"

preview_script = HERE / "preview.py"
exec(compile(preview_script.read_text(encoding="utf8"), str(preview_script), "exec"))
print("Staged in", out)
