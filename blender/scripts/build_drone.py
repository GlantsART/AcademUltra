"""Builds only the kamikaze FPV drone (game/assets/models/fpv_drone.glb + previews).

Run from the project root: blender -b --factory-startup --python-exit-code 1 -P blender/scripts/build_drone.py
(or tools/blender/run_blender.ps1 blender/scripts/build_drone.py). The log is also written to
logs/blender-build_drone.log, because stdout of the Microsoft Store launcher is not captured.
"""
from pathlib import Path
import sys
sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))

if __name__ == '__main__':
    import prop_drone
    prop_drone.run()
