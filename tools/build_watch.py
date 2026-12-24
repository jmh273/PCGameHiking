# /// script
# requires-python = "==3.13.*"
# dependencies = ["bleak==3.1.0", "pyinstaller==6.22.3"]
# ///
"""把 watch_link.py 做成不需要 Python 的程式:uv run tools/build_watch.py <輸出資料夾> <授權資料夾>"""
import shutil, sys, tempfile
from importlib.metadata import distributions
from pathlib import Path

import PyInstaller.__main__

out, licenses = Path(sys.argv[1]).resolve(), Path(sys.argv[2]).resolve()
with tempfile.TemporaryDirectory() as work:
    PyInstaller.__main__.run([
        str(Path(__file__).with_name("watch_link.py")), "--onedir", "--console", "--noconfirm", "--log-level", "WARN",
        "--name", "watch_link", "--contents-directory", "lib",
        "--distpath", f"{work}/dist", "--workpath", f"{work}/work", "--specpath", work])
    shutil.copytree(f"{work}/dist/watch_link", out)

text = "== Python ==\n" + (Path(sys.base_prefix) / "LICENSE.txt").read_text("utf-8")
for package in sorted(distributions(), key=lambda d: d.name.lower()):
    if package.name.lower().startswith(("bleak", "winrt", "typing", "pyinstaller")) and package.name != "pyinstaller-hooks-contrib":
        files = [f for f in package.files or [] if "dist-info" in str(f) and any(w in f.name.upper() for w in ("LICENSE", "COPYING"))]
        if not files:
            sys.exit(f"{package.name} 沒有授權檔")
        for file in files:
            text += f"\n\n== {package.name} {package.version} ==\n" + Path(package.locate_file(file)).read_text("utf-8")
(licenses / "Watch-LICENSES.txt").write_text(text, "utf-8")
