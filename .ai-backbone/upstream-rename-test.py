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
print("ok")
