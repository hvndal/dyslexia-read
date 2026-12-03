import pathlib
import sys
import tempfile

HERE = pathlib.Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent))


def make_project(files):
    """files: {relative path under DyslexiaRead/: swift source}. Returns (root, app_dir, core_dir)."""
    root = pathlib.Path(tempfile.mkdtemp(prefix="l10n-test-"))
    app = root / "DyslexiaRead"
    for rel, src in files.items():
        p = app / rel
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_text(src, encoding="utf-8")
    return root, app, root / "core-missing"
