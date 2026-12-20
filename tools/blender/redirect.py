"""Loaded before every asset script (blender -P redirect.py -P script.py).

D:\\Blender\\blender.exe carries a Low integrity label, so Blender may only write under
%USERPROFILE%\\AppData\\LocalLow. Writes aimed at the project's game\\ and blender\\previews\\
folders are sent to a fresh per-run staging folder there ($ULTRA_STAGE); run_blender.ps1 copies it
back only after a successful run and then deletes it. Reads/stats prefer the file staged by this run
and fall back to the project copy (inputs). The project root comes from $ULTRA_ROOT or from this file's location (tools/blender/../..).
Only needed for a Blender that cannot write into the project (see run_blender.ps1).
"""
import builtins
import os

import bpy

def _project_root():
    """Project root: $ULTRA_ROOT (set by run_blender.ps1), else derived from this file (tools/blender/..)."""
    env = os.environ.get("ULTRA_ROOT")
    if env:
        return os.path.normpath(env)
    try:
        return os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
    except NameError:  # run through exec without __file__
        return os.getcwd()


ROOT = _project_root()
# A fresh stage directory per run ($ULTRA_STAGE, created by run_blender.ps1 and copied back only after a
# successful run). The shared LocalLow\UltraAcadem folder is only the fallback for manual runs.
STAGE = os.path.normpath(os.environ.get("ULTRA_STAGE") or
                         os.path.join(os.environ.get("USERPROFILE", ""), "AppData", "LocalLow", "UltraAcadem"))
_MAPPED_TOPS = ("game" + os.sep, "blender" + os.sep + "previews")

_orig_makedirs = os.makedirs
_orig_open = builtins.open
_orig_exists = os.path.exists
_orig_isfile = os.path.isfile
_orig_getsize = os.path.getsize


def mapp(p):
    try:
        s = os.fspath(p)
    except TypeError:
        return p
    if isinstance(s, bytes) or not s:
        return p
    n = os.path.normpath(os.path.abspath(bpy.path.abspath(s) if s.startswith("//") else s))
    if n.lower().startswith(ROOT.lower() + os.sep):
        rel = n[len(ROOT) + 1:]
        if rel.lower().startswith(_MAPPED_TOPS) or rel.lower() == "blender" + os.sep + "previews":
            return os.path.join(STAGE, rel)
    return p


def prefer(p):
    """The file this run staged for p if there is one (written earlier in this run: the stage is fresh),
    otherwise p itself (inputs and files of the project that were not written by this run)."""
    t = mapp(p)
    if t is not p and os.fspath(t) != os.fspath(p) and _orig_exists(t):
        return t
    return p


def _makedirs(name, mode=0o777, exist_ok=False):
    return _orig_makedirs(mapp(name), mode, exist_ok)


def _open(file, mode="r", *args, **kwargs):
    if isinstance(file, (str, os.PathLike)):
        if any(c in mode for c in "wax+"):
            target = mapp(file)
            if target != file:
                _orig_makedirs(os.path.dirname(target), exist_ok=True)
            file = target
        else:
            file = prefer(file)
    return _orig_open(file, mode, *args, **kwargs)


def _exists(p):
    return _orig_exists(p) or _orig_exists(mapp(p))


def _isfile(p):
    return _orig_isfile(prefer(p)) or _orig_isfile(p)


def _getsize(p):
    return _orig_getsize(prefer(p))


os.makedirs = _makedirs
builtins.open = _open
os.path.exists = _exists
os.path.isfile = _isfile
os.path.getsize = _getsize

try:
    import io_scene_gltf2

    _cls = io_scene_gltf2.ExportGLTF2
    _orig_exec = _cls.execute

    def _exec(self, context):
        target = mapp(self.filepath)
        if target != self.filepath:
            _orig_makedirs(os.path.dirname(target), exist_ok=True)
            self.filepath = target
        return _orig_exec(self, context)

    _cls.execute = _exec
except Exception as e:  # noqa: BLE001
    print("REDIRECT: gltf patch failed:", e)


def _render_pre(scene, *_):
    fp = scene.render.filepath
    target = mapp(bpy.path.abspath(fp))
    if target != bpy.path.abspath(fp):
        _orig_makedirs(os.path.dirname(target), exist_ok=True)
        scene.render.filepath = target


bpy.app.handlers.render_pre.append(_render_pre)

# pathlib goes through io.open, not builtins.open
import pathlib

_P = pathlib.Path
_orig_p_open = _P.open
_orig_p_mkdir = _P.mkdir
_orig_p_exists = _P.exists
_orig_p_is_file = _P.is_file


def _p_open(self, mode="r", *args, **kwargs):
    if any(c in mode for c in "wax+"):
        t = mapp(self)
        if t is not self and os.fspath(t) != os.fspath(self):
            _orig_makedirs(os.path.dirname(t), exist_ok=True)
            return _orig_p_open(_P(t), mode, *args, **kwargs)
    else:
        t = prefer(os.fspath(self))     # a file staged by this run wins over the project copy
        if t is not self and os.fspath(t) != os.fspath(self):
            return _orig_p_open(_P(t), mode, *args, **kwargs)
    return _orig_p_open(self, mode, *args, **kwargs)


def _p_mkdir(self, mode=0o777, parents=False, exist_ok=False):
    t = mapp(self)
    if os.fspath(t) != os.fspath(self):
        return _orig_makedirs(t, exist_ok=True)
    return _orig_p_mkdir(self, mode, parents, exist_ok)


def _p_exists(self, *a, **k):
    return _orig_p_exists(self, *a, **k) or _orig_exists(mapp(self))


def _p_is_file(self, *a, **k):
    return _orig_isfile(prefer(os.fspath(self))) or _orig_p_is_file(self, *a, **k)


_orig_p_stat = _P.stat


def _p_stat(self, *a, **k):
    s = os.fspath(self)
    t = prefer(s)                       # the staged file of this run first (fresh size / mtime), then the project
    if t != s:
        return os.stat(t)
    return _orig_p_stat(self, *a, **k)


_P.stat = _p_stat
_P.open = _p_open
_P.mkdir = _p_mkdir
_P.exists = _p_exists
_P.is_file = _p_is_file


# bpy.ops.render.render(write_still=True) reads the output path before render_pre fires
class _RenderOps:
    def __init__(self, inner):
        self._inner = inner

    def __getattr__(self, name):
        op = getattr(self._inner, name)
        if name != "render":
            return op

        def wrapped(*a, **kw):
            sc = bpy.context.scene
            fp = bpy.path.abspath(sc.render.filepath)
            t = mapp(fp)
            if t != fp:
                _orig_makedirs(os.path.dirname(t), exist_ok=True)
                sc.render.filepath = t
            return op(*a, **kw)

        return wrapped


try:
    bpy.ops.render = _RenderOps(bpy.ops.render)
except Exception as e:  # noqa: BLE001
    print("REDIRECT: render patch failed:", e)

print("REDIRECT: active ->", STAGE)
