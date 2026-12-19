"""Run from the project root with Blender -b --factory-startup -P this_file.
After --, optional asset names restrict the build. No other groups are touched.
"""
from pathlib import Path
import sys
sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
import prop_playground
import prop_street
from common_props import run

PLAY = 'swing slide climber carousel sandbox'.split()
STREET = 'bench street_lamp trash_container garage fence_section bus_stop kiosk power_pole laundry_pole snowman barricade'.split()
if __name__ == '__main__':
    run({**{n:getattr(prop_playground,n) for n in PLAY}, **{n:getattr(prop_street,n) for n in STREET}})
