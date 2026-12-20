"""Build only the rail rescuer: tools/blender/run_blender.ps1 blender/scripts/build_arkady.py."""
from pathlib import Path
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))

if __name__ == '__main__':
    import char_arkady
    char_arkady.run()
