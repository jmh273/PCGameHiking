"""路線清單 routes.json 的檢查與更新,由 .github/workflows/route-release.yml 使用。

  check <tag>              確認 tag 與 data/<id>/pack.json 相符,而且比清單上的新;印出 id
  update <tag> <路線包>    把路線包的大小、雜湊與網址寫進清單
"""
import hashlib
import json
import re
import sys
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PROJECT = "jmh273/PCGameHiking"


def parse(tag):
    match = re.fullmatch(r"route-([a-z][a-z0-9_]{0,31})-v([1-9]\d*)", tag)
    if not match:
        sys.exit(f"tag '{tag}' 不是 route-<id>-v<版本>")
    return match[1], int(match[2])


def load(root):
    return json.loads((root / "routes.json").read_text("utf-8"))


def published(catalog, route):
    return next((item for item in catalog["routes"] if item["id"] == route), None)


def check(tag, root=ROOT):
    route, version = parse(tag)
    path = root / "data" / route / "pack.json"
    if not path.exists():
        sys.exit(f"沒有 data/{route}/pack.json")
    pack = json.loads(path.read_text("utf-8"))
    if pack["id"] != route or pack["version"] != version:
        sys.exit(f"tag 是第 {version} 版,pack.json 是「{pack['id']}」第 {pack['version']} 版")
    old = published(load(root), route)
    if old and old["version"] >= version:
        sys.exit(f"清單上已是第 {old['version']} 版")
    return route


def update(tag, archive, root=ROOT):
    route, version = parse(tag)
    data = Path(archive).read_bytes()
    pack = json.loads(zipfile.ZipFile(archive).read("pack.json"))
    if pack["id"] != route or pack["version"] != version:
        sys.exit(f"路線包是「{pack['id']}」第 {pack['version']} 版,和 {tag} 不符")
    catalog = load(root)
    old = published(catalog, route)
    if old and old["version"] >= version:
        sys.exit(f"清單上已是第 {old['version']} 版")
    entry = {"id": route, "name": pack["name"], "version": version, "needs": pack["format"], "size": len(data),
             "sha256": hashlib.sha256(data).hexdigest(),
             "url": f"https://github.com/{PROJECT}/releases/download/{tag}/PCGameHiking-{tag}.zip"}
    catalog["routes"] = sorted([item for item in catalog["routes"] if item["id"] != route] + [entry], key=lambda item: item["id"])
    (root / "routes.json").write_text(json.dumps(catalog, ensure_ascii=False, indent=2) + "\n", "utf-8", newline="\n")


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")
    sys.stderr.reconfigure(encoding="utf-8")
    if len(sys.argv) == 3 and sys.argv[1] == "check":
        print(check(sys.argv[2]))
    elif len(sys.argv) == 4 and sys.argv[1] == "update":
        update(sys.argv[2], sys.argv[3])
    else:
        sys.exit(__doc__)
