"""Build only the two viewmodels and the phone agent."""
from pathlib import Path
import sys
sys.dont_write_bytecode=True
sys.path.insert(0,str(Path(__file__).resolve().parent))

if __name__=='__main__':
    import weapon_shotgun, weapon_ak74, char_agent
    for module in (weapon_shotgun, weapon_ak74, char_agent):
        module.build()
