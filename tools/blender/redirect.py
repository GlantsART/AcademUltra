"""Loaded before every asset script (blender -P redirect.py -P script.py).

D:\\Blender\\blender.exe carries a Low integrity label, so Blender may only write under
%USERPROFILE%\\AppData\\LocalLow. Writes aimed at the project's game\\ and blender\\previews\\
folders are sent to a staging folder there; run_blender.ps1 copies them back afterwards.
"""
import builtins
import os

import bpy

ROOT = os.path.normpath(r"D:\development\vibecodding\UltraAcadem")
STAGE = os.path.join(os.environ.get("USERPROFILE", ""), "AppData", "LocalLow", "UltraAcadem")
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


def _makedirs(name, mode=0o777, exist_ok=False):
    return _orig_makedirs(mapp(name), mode, exist_ok)


def _open(file, mode="r", *args, **kwargs):
    if isinstance(file, (str, os.PathLike)):
        if any(c in mode for c in "wax+"):
            target = mapp(file)
            if target != file:
                _orig_makedirs(os.path.dirname(target), exist_ok=True)
            file = target
        elif not _orig_exists(file) and _orig_exists(mapp(file)):
            file = mapp(file)
    return _orig_open(file, mode, *args, **kwargs)


def _exists(p):
    return _orig_exists(p) or _orig_exists(mapp(p))


def _isfile(p):
    return _orig_isfile(p) or _orig_isfile(mapp(p))


def _getsize(p):
    return _orig_getsize(p) if _orig_exists(p) else _orig_getsize(mapp(p))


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
    elif not _orig_exists(os.fspath(self)) and _orig_exists(mapp(os.fspath(self))):
        return _orig_p_open(_P(mapp(os.fspath(self))), mode, *args, **kwargs)
    return _orig_p_open(self, mode, *args, **kwargs)


def _p_mkdir(self, mode=0o777, parents=False, exist_ok=False):
    t = mapp(self)
    if os.fspath(t) != os.fspath(self):
        return _orig_makedirs(t, exist_ok=True)
    return _orig_p_mkdir(self, mode, parents, exist_ok)


def _p_exists(self, *a, **k):
    return _orig_p_exists(self, *a, **k) or _orig_exists(mapp(self))


def _p_is_file(self, *a, **k):
    return _orig_p_is_file(self, *a, **k) or _orig_isfile(mapp(self))


_orig_p_stat = _P.stat


def _p_stat(self, *a, **k):
    s = os.fspath(self)
    if not _orig_exists(s):
        t = mapp(s)
        if t != s and _orig_exists(t):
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
