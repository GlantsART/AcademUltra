"""Build and verify all eight winter landscape assets from a clean Blender."""
import sys
from pathlib import Path

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
from common_nature import run
import nat_trees
import nat_snow

if __name__ == '__main__':
    run(nat_trees.build, ('pine_tall', 'pine_mid', 'spruce', 'birch'))
    run(nat_snow.build, ('bush_snow', 'snowdrift_1', 'snowdrift_2', 'snowdrift_3'))
