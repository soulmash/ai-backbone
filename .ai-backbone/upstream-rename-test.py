"""A cache file held open by another process must not stop the rename (WinError 5).
Run: python3 .ai-backbone/upstream-rename-test.py"""
import importlib.util
import os
import sys
import tempfile
import threading
import time
from pathlib import Path

here = Path(__file__).resolve().parent
spec = importlib.util.spec_from_file_location("u", here / "upstream.py")
u = importlib.util.module_from_spec(spec)
spec.loader.exec_module(u)

with tempfile.TemporaryDirectory() as tmp:
    d = Path(tmp)
    target, new = d / "cache.json", d / "cache.json.tmp"
    target.write_text("old")
    new.write_text("new")
    held = open(target, "rb")  # on Windows this blocks replace/rename of the target

    def release():
        time.sleep(0.5)
        held.close()

    threading.Thread(target=release).start()
    u._retry_rename(new, target, replace=True)
    assert target.read_text() == "new", "the replace did not land"

    # a file that stays open is still an error, not an endless wait
    if os.name == "nt":
        other, src = d / "b.json", d / "b.tmp"
        other.write_text("x")
        src.write_text("y")
        with open(other, "rb"):
            try:
                u._retry_rename(src, other, replace=True, tries=2, wait=0.01)
            except PermissionError:
                pass
            else:
                sys.exit("expected PermissionError while the file stays open")

# ---- directory rename failure: adv_fetch puts the old database back ----
import io
import tarfile
import types


def archive():
    buf = io.BytesIO()
    with tarfile.open(fileobj=buf, mode="w:gz") as t:
        body = b"advisory"
        info = tarfile.TarInfo("db/crates/foo/RUSTSEC-1.md")
        info.size, info.mtime = len(body), 1700000000
        t.addfile(info, io.BytesIO(body))
    return buf.getvalue()


class Reply:
    def __init__(self, data):
        self.data = data

    def __enter__(self):
        return self

    def __exit__(self, *a):
        return False

    def read(self):
        return self.data


class FakeOs:
    """The real os, claiming to be the given system."""

    def __init__(self, name):
        self._name = name

    def __getattr__(self, attr):
        return getattr(os, attr)

    name = property(lambda self: self._name)


real_urlopen, real_rename, real_sleep = u.urllib.request.urlopen, os.rename, u.time.sleep
sleeps = []
u.urllib.request.urlopen = lambda *a, **k: Reply(archive())
u.time.sleep = sleeps.append
try:
    with tempfile.TemporaryDirectory() as tmp:
        db = Path(tmp) / "advisory-db"
        (db / "crates").mkdir(parents=True)
        (db / "keep.txt").write_text("old database")

        def deny_new(src, dst, *a, **k):
            # the move of the fresh folder into place is refused, as when a scanner holds it
            if Path(dst) == db and Path(src).name.startswith("advisory-db.") and ".old." not in Path(src).name:
                raise PermissionError(5, "Access is denied")
            return real_rename(src, dst, *a, **k)

        os.rename = deny_new
        try:
            u.adv_fetch(db)
        finally:
            os.rename = real_rename
        assert (db / "keep.txt").read_text() == "old database", "the old database was not put back"
        assert not list(Path(tmp).glob("advisory-db.old.*")), "the old folder was left behind"
        assert not list(Path(tmp).glob("advisory-db.*")), "the fresh folder was left behind"

    # non-Windows: PermissionError goes up at once, with no sleep
    with tempfile.TemporaryDirectory() as tmp:
        a, b = Path(tmp) / "a", Path(tmp) / "b"
        a.write_text("x")
        sleeps.clear()
        real_os, calls = u.os, []

        def refuse(src, dst):
            calls.append(1)
            raise PermissionError(13, "denied")

        fake = FakeOs("posix")
        fake.replace = refuse
        u.os = fake
        try:
            u._retry_rename(a, b, replace=True)
        except PermissionError:
            pass
        else:
            sys.exit("expected PermissionError on a non-Windows system")
        finally:
            u.os = real_os
        assert calls == [1], f"non-Windows tried {len(calls)} times"
        assert sleeps == [], "non-Windows slept before raising"
finally:
    u.urllib.request.urlopen, u.time.sleep = real_urlopen, real_sleep
print("ok")
