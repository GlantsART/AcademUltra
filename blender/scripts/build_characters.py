"""Build all four character assets from a Blender background session."""
from pathlib import Path
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))

import char_anton
import char_grannies
from common_chars import reset, preview


def group_preview():
    reset()
    group=[]
    for i in (1,2,3):
        pieces=char_grannies.build(i)
        for o in pieces:
            if not o.parent:
                o.location.x+=(2-i)*.84
            o.name=f'Lineup{i}_{o.name}'
        group.extend(pieces)
    preview('grannies_all',group,(.21,1,.14))


if __name__=='__main__':
    char_anton.run()
    char_grannies.run()
    group_preview()
