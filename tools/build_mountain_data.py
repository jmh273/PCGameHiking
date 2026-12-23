# /// script
# requires-python = ">=3.12"
# dependencies = ["numpy==2.3.5"]
# ///
"""由內政部 DTM 與 OSM 摘錄產生地形檔與路線檔。用法:uv run tools/build_mountain_data.py yushan [--no-carve]

輸出 data/<id>/terrain.bin(小端序):
  int32 ×6:欄數、列數、格距 m、細分數、細分格數、高程倍率
  uint16 欄×列:高程 × 倍率,列由北向南
  uint16 ×2 × 細分格數:格子的欄、列
  uint16 ×(細分數+1)² × 細分格數:細分後的高程 × 倍率
輸出 data/<id>/route.json:平面座標以範圍西北角為原點,x 向東、z 向南,單位公尺。
"""
import hashlib, json, subprocess, sys, zipfile
from pathlib import Path
import numpy as np

ROOT = Path(__file__).resolve().parent.parent
CELL, SUB, SCALE = 20, 5, 10
STEP = 5.0           # 步道取樣間距
SMOOTH = 45.0        # 步道高程平滑(高斯標準差,公尺)
MAX_GRADE = 0.55
CORE, BAND = 4.6, 50.0   # 路面半寬、細分範圍
MAX_OFFSET = 60.0


def fail(message):
    sys.exit(f"[DATA] {message}")


def to_twd97(lat, lon):
    a, f, k0 = 6378137.0, 1 / 298.257222101, 0.9999
    e2 = f * (2 - f); ep = e2 / (1 - e2)
    p, l = np.radians(lat), np.radians(np.asarray(lon) - 121)
    n = a / np.sqrt(1 - e2 * np.sin(p) ** 2)
    t, c, q = np.tan(p) ** 2, ep * np.cos(p) ** 2, l * np.cos(p)
    m = a * ((1 - e2/4 - 3*e2**2/64 - 5*e2**3/256) * p - (3*e2/8 + 3*e2**2/32 + 45*e2**3/1024) * np.sin(2*p)
             + (15*e2**2/256 + 45*e2**3/1024) * np.sin(4*p) - 35*e2**3/3072 * np.sin(6*p))
    x = 250000 + k0 * n * (q + (1-t+c) * q**3/6 + (5 - 18*t + t*t + 72*c - 58*ep) * q**5/120)
    y = k0 * (m + n * np.tan(p) * (q*q/2 + (5-t+9*c+4*c*c) * q**4/24 + (61 - 58*t + t*t + 600*c - 330*ep) * q**6/720))
    return x, y


def load_dtm(source):
    path = ROOT / "build" / "dtm" / source["file"]
    if not path.exists():
        path.parent.mkdir(parents=True, exist_ok=True)
        # 用系統的 curl:該網站的憑證不符合 Python 較嚴格的檢查,但能通過 Windows 的驗證。
        subprocess.run(["curl", "-fsSL", "--retry", "3", "-o", str(path), source["url"]], check=True)
    actual = hashlib.sha256(path.read_bytes()).hexdigest()
    if actual != source["sha256"]:
        fail(f"{source['file']} 的 SHA-256 不符:預期 {source['sha256']},實際 {actual}")
    return zipfile.ZipFile(path)


def load_grid(config):
    e0, n0, e1, n1 = config["bounds"]
    grid = np.full(((n1 - n0) // CELL + 1, (e1 - e0) // CELL + 1), np.nan)
    archive = load_dtm(config["dtm"])
    for sheet in config["dtm"]["sheets"]:
        data = np.array(archive.read(f"{sheet}dem.grd").split(), float).reshape(-1, 3)
        col = ((data[:, 0] - e0) / CELL).round().astype(int)
        row = ((n1 - data[:, 1]) / CELL).round().astype(int)
        ok = (row >= 0) & (row < grid.shape[0]) & (col >= 0) & (col < grid.shape[1]) & (data[:, 2] > -100)
        grid[row[ok], col[ok]] = data[ok, 2]
    if np.isnan(grid).any():
        fail(f"地形有 {int(np.isnan(grid).sum())} 格沒有資料")
    return grid


def sample(grid, x, z):
    u, v = np.asarray(x) / CELL, np.asarray(z) / CELL
    i = np.clip(np.floor(u).astype(int), 0, grid.shape[1] - 2)
    j = np.clip(np.floor(v).astype(int), 0, grid.shape[0] - 2)
    u, v = u - i, v - j
    return (grid[j, i] * (1-u) * (1-v) + grid[j, i+1] * u * (1-v)
            + grid[j+1, i] * (1-u) * v + grid[j+1, i+1] * u * v)


def nearest(px, pz, x, z, s):
    """每個 (px, pz) 到折線的最短距離與該處沿線距離。"""
    px, pz = np.atleast_1d(px), np.atleast_1d(pz)
    dx, dz = np.diff(x), np.diff(z)
    best = np.full(len(px), np.inf); along = np.zeros(len(px))
    for a in range(0, len(px), 2000):
        qx, qz = px[a:a+2000, None], pz[a:a+2000, None]
        t = np.clip(((qx - x[:-1]) * dx + (qz - z[:-1]) * dz) / (dx*dx + dz*dz), 0, 1)
        d = np.hypot(x[:-1] + t*dx - qx, z[:-1] + t*dz - qz)
        k = d.argmin(1); r = np.arange(len(k))
        best[a:a+2000] = d[r, k]; along[a:a+2000] = s[k] + t[r, k] * np.diff(s)[k]
    return best, along


def chain(ways):
    line = list(ways[0])
    for way in ways[1:]:
        if way[0] != line[-1]:
            way = way[::-1]
        if way[0] != line[-1]:
            fail("主線的路段沒有相連")
        line += way[1:]
    return np.array(line)


def smooth_profile(raw):
    half = int(3 * SMOOTH / STEP)
    kernel = np.exp(-0.5 * (np.arange(-half, half + 1) * STEP / SMOOTH) ** 2)
    # 端點以奇對稱延伸,起點與山頂的高程不變。
    padded = np.r_[2*raw[0] - raw[half:0:-1], raw, 2*raw[-1] - raw[-2:-half-2:-1]]
    h = np.convolve(padded, kernel / kernel.sum(), "valid")
    limit = MAX_GRADE * STEP
    for _ in range(400):   # 把過陡處的高差往兩側分攤
        d = np.diff(h); over = np.sign(d) * np.maximum(np.abs(d) - limit, 0)
        if np.abs(over).max() < 1e-4:
            break
        h[:-1] += over / 2; h[1:] -= over / 2
    return h


def expose_trail(carved, fine, shape, tx, th, tz):
    """髮夾彎上下兩段共用頂點時,較低那段會被蓋住;把蓋住路面的頂點壓低到露出為止。"""
    n = SUB + 1
    r = (fine[:, 0, None, None] * SUB + np.arange(n)[None, :, None] + np.zeros((1, 1, n), int)).ravel()
    c = (fine[:, 1, None, None] * SUB + np.arange(n)[None, None, :] + np.zeros((1, n, 1), int)).ravel()
    full = np.full(((shape[0] - 1) * SUB + 1, (shape[1] - 1) * SUB + 1), np.nan)
    full[r, c] = carved
    q = np.linspace(0, len(tx) - 1, (len(tx) - 1) * 5 + 1)
    k = np.arange(len(tx))
    x, y, z = np.interp(q, k, tx), np.interp(q, k, th), np.interp(q, k, tz)
    gx, gz = np.gradient(x), np.gradient(z); size = np.hypot(gx, gz)
    sides = [-0.9, 0.0, 0.9]
    px = np.concatenate([x - gz / size * w for w in sides]) / (CELL / SUB)
    pz = np.concatenate([z + gx / size * w for w in sides]) / (CELL / SUB)
    limit = np.tile(y, len(sides)) - 0.1
    i, j = np.floor(px).astype(int), np.floor(pz).astype(int)
    u, v = px - i, pz - j
    # 與遊戲相同的三角形:對角線由西北到東南
    upper = u >= v
    corners = [(j, i), (np.where(upper, j, j + 1), np.where(upper, i + 1, i)), (j + 1, i + 1)]
    weights = [1 - np.maximum(u, v), np.abs(u - v), np.minimum(u, v)]
    for _ in range(200):
        over = sum(full[a] * w for a, w in zip(corners, weights)) - limit
        if over.max() < 0.01:
            return full[r, c]
        push = np.maximum(over, 0)
        for a, w in zip(corners, weights):
            np.minimum.at(full, a, full[a] - push * (w > 0.05))
    fail("無法讓路面完全露出地形")


def main():
    config = json.loads((ROOT / "data/source" / f"{sys.argv[1]}.json").read_text("utf-8"))
    osm = json.loads((ROOT / "data/source" / f"{sys.argv[1]}-osm.json").read_text("utf-8"))
    items = {(e["type"], e["id"]): e for e in osm["elements"]}
    e0, n0, e1, n1 = config["bounds"]

    def local(lat, lon):
        x, y = to_twd97(lat, lon)
        return x - e0, n1 - y

    def at(node):
        return local(items["node", node]["lat"], items["node", node]["lon"])

    grid = load_grid(config)
    line = chain([[(p["lat"], p["lon"]) for p in items["way", w]["geometry"]] for w in config["main_ways"]])
    x, z = local(line[:, 0], line[:, 1])
    keep = np.r_[True, np.hypot(np.diff(x), np.diff(z)) > 0.01]
    x, z = x[keep], z[keep]
    s = np.r_[0, np.cumsum(np.hypot(np.diff(x), np.diff(z)))]

    # 里程:里程樁與有座標的地標
    marks = [(float(km), node, f"{km}K 里程樁") for km, node in config["milestones"].items()]
    marks += [(p["km"], p["osm"], p["name"]) for p in config["places"] if "osm" in p]
    points = []
    for km, node, name in sorted(marks):
        off, along = nearest(*at(node), x, z, s)
        if off[0] > MAX_OFFSET:
            fail(f"{name} 距離步道 {off[0]:.0f} m,超過 {MAX_OFFSET:.0f} m")
        points.append((km, float(along[0]), name))
    for a, b in zip(points, points[1:]):
        if b[0] <= a[0] or b[1] <= a[1]:
            fail(f"里程沒有遞增:{a[2]} → {b[2]}")
    kms = np.array([p[0] for p in points]); dist = np.array([p[1] for p in points])
    # 起點與終點以外的線段裁掉,步道剛好由第一個到最後一個校正點
    q = np.r_[np.arange(dist[0], dist[-1], STEP), dist[-1]]
    if q[-1] - q[-2] < 1:
        q = np.delete(q, -2)
    tx, tz = np.interp(q, s, x), np.interp(q, s, z)
    tkm = np.interp(q, dist, kms)
    raw = sample(grid, tx, tz)
    th = smooth_profile(raw)
    ts = q - q[0]

    # 細分步道附近的格子並修出路面
    rows, cols = grid.shape
    cx, cz = np.meshgrid((np.arange(cols - 1) + .5) * CELL, (np.arange(rows - 1) + .5) * CELL)
    near = (cx > tx.min() - 100) & (cx < tx.max() + 100) & (cz > tz.min() - 100) & (cz < tz.max() + 100)
    d = np.full(cx.shape, np.inf)
    d[near], _ = nearest(cx[near], cz[near], tx, tz, ts)
    fine = np.argwhere(d < BAND + CELL)          # (列, 欄)
    offs = np.arange(SUB + 1) * CELL / SUB
    fx = fine[:, 1, None, None] * CELL + offs[None, None, :]
    fz = fine[:, 0, None, None] * CELL + offs[None, :, None]
    fx, fz = np.broadcast_arrays(fx, fz)
    base = sample(grid, fx.ravel(), fz.ravel())
    if "--no-carve" in sys.argv:
        carved = base
    else:
        dd, along = nearest(fx.ravel(), fz.ravel(), tx, tz, ts)
        target = np.interp(along, ts, th) - 0.15
        width = np.clip(np.abs(target - base) * 2.5, 6, BAND - CORE)
        t = np.clip((dd - CORE) / width, 0, 1); t = t * t * (3 - 2 * t)
        carved = expose_trail(target * (1 - t) + base * t, fine, grid.shape, tx, th, tz)
    u16 = lambda a: np.round(np.asarray(a) * SCALE).astype("<u2").tobytes()
    out = ROOT / "data" / config["id"]; out.mkdir(parents=True, exist_ok=True)
    (out / "terrain.bin").write_bytes(
        np.array([cols, rows, CELL, SUB, len(fine), SCALE], "<i4").tobytes() + u16(grid)
        + fine[:, ::-1].astype("<u2").tobytes() + u16(carved))

    where = lambda km: float(np.interp(km, tkm, ts))
    places = []
    for p in config["places"]:
        c = where(p["km"])
        item = {k: p[k] for k in ("id", "name", "km", "kind")}
        item["elevation"] = round(float(np.interp(c, ts, th)))
        item |= {"approximate": "osm" not in p, "fork": p["kind"] == "fork" or p.get("fork", False),
                 "start": p.get("start", False), "goal": p.get("goal", False), "exit": p.get("exit", False)}
        places.append(item)
    by_id = {p["id"]: p for p in places}
    segments = []
    for g in config["segments"]:
        a, b = where(by_id[g["from"]]["km"]), where(by_id[g["to"]]["km"])
        inner = (ts > a + .5) & (ts < b - .5)
        pos = np.r_[a, ts[inner], b]
        pts = [[round(float(np.interp(v, ts, w)), 2) for w in (tx, th, tz)] + [round(float(np.interp(v, ts, tkm)), 4)] for v in pos]
        segments.append({"from": g["from"], "to": g["to"], "minutes": g["up"],
                         "minutes_back": round(g["up"] * config["down_ratio"], 2), "points": pts})
    branches = []
    for b in config["branches"]:
        c = where(by_id[b["at"]]["km"]); bx, bz = np.interp(c, ts, tx), np.interp(c, ts, tz)
        if "toward" in b:
            gx, gz = at(b["toward"])
        else:   # 目的地較遠時,取支線離岔路約 100 m 處的方向
            way = items["way", b["toward_way"]]["geometry"]
            wx, wz = local(np.array([p["lat"] for p in way]), np.array([p["lon"] for p in way]))
            r = np.hypot(wx - bx, wz - bz); k = np.abs(r - 100).argmin(); gx, gz = wx[k], wz[k]
        ln = np.hypot(gx - bx, gz - bz)
        branches.append({"at": b["at"], "name": b["name"], "open": b["open"],
                         "direction": [round(float((gx - bx) / ln), 3), round(float((gz - bz) / ln), 3)]})
    route = {"id": config["id"], "name": config["name"], "places": places, "segments": segments, "branches": branches}
    text = json.dumps(route, ensure_ascii=False, separators=(",", ":")).replace('{"', '\n{"')
    (out / "route.json").write_text(text.strip() + "\n", "utf-8", newline="\n")

    grade = np.abs(np.diff(th[::2])) / (2 * STEP)
    print(f"步道 {ts[-1]:.0f} m;累積下降 {-np.minimum(np.diff(raw), 0).sum():.0f} → {-np.minimum(np.diff(th), 0).sum():.0f} m;"
          f"最大坡度 {grade.max():.0%};與原地形最大差 {np.abs(th - raw).max():.1f} m;細分格 {len(fine)}")


main()
