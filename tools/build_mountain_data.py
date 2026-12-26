# /// script
# requires-python = ">=3.12"
# dependencies = ["numpy==2.3.5", "tifffile==2025.10.16", "imagecodecs==2025.8.2"]
# ///
"""由內政部 DTM 與 OSM 摘錄產生地形檔與路線檔。用法:uv run tools/build_mountain_data.py <路線代號> [--no-carve]

輸出 data/<id>/terrain.bin(小端序):
  int32 ×6:欄數、列數、格距 m、細分數、細分格數、高程倍率
  uint16 欄×列:高程 × 倍率,列由北向南
  uint16 ×2 × 細分格數:格子的欄、列
  uint16 ×(細分數+1)² × 細分格數:細分後的高程 × 倍率
輸出 data/<id>/route.json:平面座標以範圍西北角為原點,x 向東、z 向南,單位公尺。
"""
import hashlib, heapq, json, subprocess, sys, zipfile
from pathlib import Path
import numpy as np

ROOT = Path(__file__).resolve().parent.parent
CELL, SUB, SCALE = 20, 5, 10
STEP = 5.0           # 步道取樣間距
SMOOTH = 45.0        # 步道高程平滑(高斯標準差,公尺)
CORE, BAND = 1.2, 50.0   # 整平的半寬、細分範圍
ROAD = 2.0           # 林道每側多整平的寬度
ROADS = {"road": ROAD, "asphalt": 2.6, "concrete": 1.0, "highway": 2.6}   # 路面種類 → 每側多整平的寬度
MAX_OFFSET = 60.0
CUT_WALL, CUT_DROP = 4.0, 13.0   # 林道開在陡坡上:內側多切高、外側多陷落的公尺數
CUT_EDGE = 5.0       # 路緣到山壁頂或崖下的水平距離
TOWER_GAP = 2.0      # 岩塔的岩腳離步道中線
TALUS = 0.6          # 岩塔腳下碎石坡的坡度
WALL, EASE = 2.3, 0.38   # 拉繩段:岩壁與岩面的坡度
GULLY = 6.0          # 吊橋中央到溪溝底的最小深度
MOUND = 6.6          # 隧道口上方覆土離路面的高度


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


def fetch(source):
    path = ROOT / "build" / "dtm" / source["file"]
    if not path.exists():
        path.parent.mkdir(parents=True, exist_ok=True)
        # 用系統的 curl:內政部網站的憑證不符合 Python 較嚴格的檢查,但能通過 Windows 的驗證。
        subprocess.run(["curl", "-fsSL", "--retry", "3", "-o", str(path), source["url"]], check=True)
    actual = hashlib.sha256(path.read_bytes()).hexdigest()
    if actual != source["sha256"]:
        fail(f"{source['file']} 的 SHA-256 不符:預期 {source['sha256']},實際 {actual}")
    return path


def load_dtm(source):
    return zipfile.ZipFile(fetch(source))


def load_raster(archive, bounds):
    """不分幅的全台檔:沒有壓縮的 float32 TIFF,一列接一列。分幅檔在縣界上缺幾張圖幅時用它。"""
    e0, n0, e1, n1 = bounds
    name = next(n for n in archive.namelist() if n.endswith(".tif"))
    step, _, _, down, west, north = map(float, archive.read(name[:-4] + ".tfw").split())
    if (step, down) != (CELL, -CELL) or (e0 - west) % CELL or (north - n1) % CELL:
        fail("全台檔的格點與這個範圍對不齊")
    rows, cols = (n1 - n0) // CELL + 1, (e1 - e0) // CELL + 1
    with archive.open(name) as tif:
        head = tif.read(8)
        tif.seek(int.from_bytes(head[4:8], "little"))
        tags = {}
        for _ in range(int.from_bytes(tif.read(2), "little")):
            entry = tif.read(12)
            size = 2 if entry[2] == 3 else 4
            tags[int.from_bytes(entry[:2], "little")] = int.from_bytes(entry[8:8 + size], "little")
        if head[:2] != b"II" or (tags[258], tags[259], tags[339]) != (32, 1, 3):
            fail("全台檔不是未壓縮的 float32")
        width = tags[256]
        tif.seek(8 + int((north - n1) // CELL) * width * 4)
        band = np.frombuffer(tif.read(rows * width * 4), "<f4").reshape(rows, width)
    left = int((e0 - west) // CELL)
    part = band[:, left:left + cols].astype(float)
    return np.where(part > -100, part, np.nan)


def blur(values, sigma):
    """高斯平滑,sigma 以格為單位;範圍外視為 0。"""
    k = np.exp(-0.5 * (np.arange(-3 * sigma, 3 * sigma + 1) / sigma) ** 2)
    size = max(values.shape) + len(k)
    for axis in (0, 1):
        full = np.fft.irfft(np.fft.rfft(values, size, axis) * np.fft.rfft(k / k.sum(), size).reshape((-1, 1) if axis == 0 else (1, -1)), size, axis)
        values = np.take(full, np.arange(values.shape[axis]) + 3 * sigma, axis)
    return values


def load_surface(source, bounds, shape):
    """Copernicus GLO-30 的一張圖磚,換到這個範圍的格點。它量到的是樹冠頂。"""
    import tifffile
    e0, _, _, n1 = bounds
    tile = tifffile.imread(fetch(source))
    row, col = np.mgrid[:shape[0], :shape[1]]
    x, y = e0 + col * float(CELL), n1 - row * float(CELL)
    lat, lon = y / 110600, 121 + (x - 250000) / 101500
    for _ in range(8):   # 反解經緯度
        px, py = to_twd97(lat, lon)
        lat, lon = lat + (y - py) / 110700, lon + (x - px) / 101500
    north, west = source["corner"]
    return sample(tile, (lon - west) * tile.shape[1] * CELL, (north - lat) * tile.shape[0] * CELL)


def fill_gap(grid, surface, x, z, levels):
    """官方資料留白的地方:山坡的形狀取自 surface,扣掉樹冠與基準面的差。
    差值由周圍的官方地形與一條路的高程 [離起點公尺, 高] 平滑推得。"""
    s = np.r_[0, np.cumsum(np.hypot(np.diff(x), np.diff(z)))]
    at = np.arange(0, levels[-1][0], CELL / 4)
    row, col = (np.interp(at, s, z) / CELL).round().astype(int), (np.interp(at, s, x) / CELL).round().astype(int)
    hole = np.isnan(grid)
    weight = (~hole).astype(float)
    known = np.where(hole, 0.0, grid)
    on_road = hole[row, col]
    known[row[on_road], col[on_road]] = np.interp(at, *np.array(levels, float).T)[on_road]
    weight[row[on_road], col[on_road]] = 8.0   # 路上的點少,加重
    surface = blur(np.pad(surface, 9, mode="edge"), 1)[9:-9, 9:-9]   # 消去單棵樹冠的起伏
    near, wide = [blur(weight * (surface - known), k) for k in (15, 80)], [blur(weight, k) for k in (15, 80)]
    trust = np.clip(wide[0] / 0.05, 0, 1)   # 附近沒有可比對的點時,用更大範圍的平均
    offset = trust * near[0] / np.maximum(wide[0], 1e-6) + (1 - trust) * near[1] / np.maximum(wide[1], 1e-6)
    guess = surface - offset
    # 與官方地形相接處的落差往缺口內漸漸消掉
    rest = np.where(hole, 0.0, grid - guess)
    for _ in range(60):
        p = np.pad(rest, 1, mode="edge")
        rest = np.where(hole, 0.985 * (p[:-2, 1:-1] + p[2:, 1:-1] + p[1:-1, :-2] + p[1:-1, 2:]) / 4, rest)
    return np.where(hole, guess + rest, grid)


def load_grid(config):
    e0, n0, e1, n1 = config["bounds"]
    grid = np.full(((n1 - n0) // CELL + 1, (e1 - e0) // CELL + 1), np.nan)
    sources = config["dtm"] if isinstance(config["dtm"], list) else [config["dtm"]]
    for source in sources:   # 縣市交界需要兩份;重疊處以先列的為準
        archive, part = load_dtm(source), np.full(grid.shape, np.nan)
        if "sheets" not in source:
            part = load_raster(archive, config["bounds"])
        for sheet in source.get("sheets", []):
            data = np.array(archive.read(f"{sheet}dem.grd").split(), float).reshape(-1, 3)
            col = ((data[:, 0] - e0) / CELL).round().astype(int)
            row = ((n1 - data[:, 1]) / CELL).round().astype(int)
            ok = (row >= 0) & (row < grid.shape[0]) & (col >= 0) & (col < grid.shape[1]) & (data[:, 2] > -100)
            part[row[ok], col[ok]] = data[ok, 2]
        grid = np.where(np.isnan(grid), part, grid)
    if np.isnan(grid).any() and "gap" not in config:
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


def nearest_within(px, pz, line, reach):
    """同 nearest,但離線超過 reach 的點不算,距離為無限大。逐段只看附近的點,長路線才不會太慢。"""
    best = np.full(len(px), np.inf); along = np.zeros(len(px))
    order = np.argsort(px, kind="stable"); sorted_x = px[order]
    x, z, s = line["x"], line["z"], line["s"]
    for a in range(0, len(x) - 1, 40):
        part = slice(a, a + 41)
        lo, hi = np.searchsorted(sorted_x, [x[part].min() - reach, x[part].max() + reach])
        near = np.sort(order[lo:hi])
        near = near[(pz[near] > z[part].min() - reach) & (pz[near] < z[part].max() + reach)]
        if len(near):
            d, t = nearest(px[near], pz[near], x[part], z[part], s[part])
            closer = d < best[near]
            best[near[closer]] = d[closer]; along[near[closer]] = t[closer]
    best[best > reach] = np.inf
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


def smooth_profile(raw, max_grade):
    half = min(int(3 * SMOOTH / STEP), len(raw) - 1)   # 很短的線用較小的視窗
    kernel = np.exp(-0.5 * (np.arange(-half, half + 1) * STEP / SMOOTH) ** 2)
    # 端點以奇對稱延伸,起點與山頂的高程不變。
    padded = np.r_[2*raw[0] - raw[half:0:-1], raw, 2*raw[-1] - raw[-2:-half-2:-1]]
    h = np.convolve(padded, kernel / kernel.sum(), "valid")
    limit = max_grade * STEP
    for _ in range(400):   # 把過陡處的高差往兩側分攤
        d = np.diff(h); over = np.sign(d) * np.maximum(np.abs(d) - limit, 0)
        if np.abs(over).max() < 1e-4:
            break
        h[:-1] += over / 2; h[1:] -= over / 2
        h[0] = raw[0]        # 起點要和相接的路等高
    return h


def terrace(line, part):
    """拉繩的陡坡:把平均的坡度改成一階階近垂直的岩壁與較緩的岩面。回傳各岩壁的 [起, 迄] 里程。"""
    a, b = np.interp([part["from"], part["to"]], line["km"], line["s"])
    low, high = np.interp([a, b], line["s"], line["h"])
    if high < low:   # 往前是下坡:把線倒過來做,再倒回去
        end = line["s"][-1]
        back = {w: line[w][::-1] for w in ("x", "z", "raw", "h")} | {"s": end - line["s"][::-1], "km": -line["km"][::-1], "name": line["name"]}
        walls = terrace(back, part | {"from": -part["to"], "to": -part["from"]})
        for w in ("x", "z", "raw", "h"):
            line[w] = back[w][::-1]
        line["s"], line["km"] = end - back["s"][::-1], -back["km"][::-1]
        return [[-b, -a] for a, b in walls[::-1]]
    run, rise = (b - a) / part["steps"], (high - low) / part["steps"]
    if rise < 2:
        fail(f"{line['name']} {part['from']}K 的拉繩段沒有升高")
    ease = min(EASE, 0.55 * rise / run)
    wall = (rise - ease * run) / (WALL - ease)   # 岩壁的水平長度
    knots = [(a, low)]; walls = []
    for i in range(part["steps"]):
        s, h = a + run * i, low + rise * i
        foot = s + (run - wall) * 0.6            # 岩壁前後都有落腳的岩面
        knots += [(foot, h + ease * (foot - s)), (foot + wall, h + ease * (foot - s) + WALL * wall)]
        walls.append((foot, foot + wall))
    knots.append((b, high))
    fresh = np.unique(np.round(np.r_[line["s"][(line["s"] <= a) | (line["s"] >= b)], np.arange(a, b, 1.0), [k[0] for k in knots]], 3))
    for w in ("x", "z", "km", "raw", "h"):
        line[w] = np.interp(fresh, line["s"], line[w])
    on = (fresh >= a) & (fresh <= b)
    line["h"][on] = np.interp(fresh[on], *np.array(knots).T); line["s"] = fresh
    return [[round(float(v), 4) for v in np.interp(w, line["s"], line["km"])] for w in walls]


def roadside(part, geometry, line, grid):
    """登山口旁的公路:只取路口前後 reach 公尺,高程配合步道起點。回傳 {x, z, s, h}。
    behind:步道本身就是這條公路時,只取起點後方的一段,路才不會在身後斷掉。"""
    start = [line[w][0] for w in "xzh"]
    x, z = geometry
    s = np.r_[0, np.cumsum(np.hypot(np.diff(x), np.diff(z)))]
    middle = nearest(*start[:2], x, z, s)[1][0]
    q = np.arange(max(0, middle - part["reach"]), min(s[-1], middle + part["reach"]), 4.0)
    tx, tz = np.interp(q, s, x), np.interp(q, s, z)
    h = smooth_profile(sample(grid, tx, tz), 0.12)
    h += start[2] - np.interp(middle, q, h)
    if part.get("behind"):
        ahead = [float(np.interp(part["reach"], line["s"], line[w])) for w in "xz"]
        sides = [np.r_[q[q < middle - 0.5], middle], np.r_[q[q > middle + 0.5][::-1], middle]]   # 都走向起點
        keep = max(sides, key=lambda p: float(np.hypot(np.interp(p[0], s, x) - ahead[0], np.interp(p[0], s, z) - ahead[1])))
        tx, tz, h = np.interp(keep, s, x), np.interp(keep, s, z), np.interp(keep, q, h)
        return {"x": tx, "z": tz, "s": np.abs(keep - keep[0]), "h": h}
    return {"x": tx, "z": tz, "s": q - q[0], "h": h}


def expose_trail(carved, fine, shape, lines):
    """髮夾彎上下兩段共用頂點時,較低那段會被蓋住;把蓋住路面的頂點壓低到露出為止。"""
    n = SUB + 1
    r = (fine[:, 0, None, None] * SUB + np.arange(n)[None, :, None] + np.zeros((1, 1, n), int)).ravel()
    c = (fine[:, 1, None, None] * SUB + np.arange(n)[None, None, :] + np.zeros((1, n, 1), int)).ravel()
    full = np.full(((shape[0] - 1) * SUB + 1, (shape[1] - 1) * SUB + 1), np.nan)
    full[r, c] = carved
    px, pz, limit = [], [], []
    for line in lines:
        k = np.arange(len(line["x"])); q = np.linspace(0, k[-1], k[-1] * 5 + 1)
        for a, b in line["bores"]:   # 隧道上方的山不挖開
            along = np.interp(q, k, line["s"]); q = q[(along < a - 5) | (along > b + 5)]
        x, y, z = (np.interp(q, k, line[w]) for w in ("x", "h", "z"))
        gx, gz = np.gradient(x), np.gradient(z); size = np.hypot(gx, gz)
        for w in (-0.9, 0.0, 0.9):
            px.append((x - gz / size * w) / (CELL / SUB)); pz.append((z + gx / size * w) / (CELL / SUB)); limit.append(y - 0.1)
    px, pz, limit = np.concatenate(px), np.concatenate(pz), np.concatenate(limit)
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


def trace_tower(grid, x, z, level, talus, line, part):
    """近垂直的岩塔:20 m 網格把岩壁拉成斜坡,改以 level 高程的輪廓當岩腳。

    回傳每 3 度一點的 [x, z, 岩壁頂的高程] 與各方向的岩腳半徑、碎石坡底的高程。步道貼著岩腳走的一段,岩腳靠到步道旁。"""
    angles = np.radians(np.arange(0, 360, 3)); reach = np.arange(0, 160.0, 1.0)
    ux, uz = np.cos(angles), np.sin(angles)
    profile = sample(grid, x + ux[:, None] * reach, z + uz[:, None] * reach)
    radius = (profile < level).argmax(1).astype(float)
    if (radius < 20).any():
        fail("岩塔的輪廓不完整")
    on = (line["km"] >= part[0]) & (line["km"] <= part[1])
    for _ in range(3):   # 去掉網格造成的尖角
        radius = (np.roll(radius, 1) + radius * 2 + np.roll(radius, -1)) / 4
    for i in range(len(angles)):   # 步道旁:靠近的補到步道邊,擋到的往內縮
        ray = np.arange(10, radius[i] + 20, 0.25)
        px, pz = x + ux[i] * ray, z + uz[i] * ray
        near = nearest(px, pz, line["x"], line["z"], line["s"])[0]
        hit = ray[near < TOWER_GAP + 0.3]
        beside = nearest(px, pz, line["x"][on], line["z"][on], line["s"][on])[0].min() < TOWER_GAP + 0.3
        if len(hit) and (beside or hit[0] < radius[i] + 0.5):
            radius[i] = hit[0]
    fixed = radius.copy()   # 岩腳前後相接,不突然跳動
    for _ in range(2):
        radius = np.minimum(fixed, (np.roll(radius, 1) + radius * 2 + np.roll(radius, -1)) / 4)
    at_radius = lambda r: sample(grid, x + ux * r, z + uz * r)
    foot = at_radius(radius + talus)
    for _ in range(4):
        foot = (np.roll(foot, 1) + foot * 2 + np.roll(foot, -1)) / 4
    rim = np.maximum(at_radius(np.maximum(radius - 18, 12)), foot + 50)
    for _ in range(4):
        rim = (np.roll(rim, 1) + rim * 2 + np.roll(rim, -1)) / 4
    ring = [[round(float(v), 2) for v in p] for p in zip(x + ux * radius, z + uz * radius, rim)]
    return ring, radius, foot


def lower_talus(heights, px, pz, tower):
    """岩腳以外的地面降成碎石坡,露出岩壁;岩壁後面的地面往內縮,才不會穿出來。"""
    x, z, radius, foot, talus = tower
    angle = np.degrees(np.arctan2(pz - z, px - x)) % 360 / 3
    k = np.arange(len(radius) + 1)
    r = np.interp(angle, k, np.r_[radius, radius[0]]); f = np.interp(angle, k, np.r_[foot, foot[0]])
    away = np.hypot(px - x, pz - z) - r
    skirt = f + (talus - np.clip(away, 0, talus)) * TALUS + np.clip(-away - 14, 0, None) * 20
    return np.where(away < talus, np.minimum(heights, skirt), heights), away


def outside(px, pz, ring):
    """點到封閉輪廓的距離:輪廓外為正、內為負。"""
    x, z = np.array(ring + ring[:1], float).T
    s = np.r_[0, np.cumsum(np.hypot(np.diff(x), np.diff(z)))]
    d, inside = nearest(px, pz, x, z, s)[0], np.zeros(len(px), bool)
    for a, b, c, e in zip(x, z, x[1:], z[1:]):
        cross = (b > pz) != (e > pz)
        inside[cross] ^= px[cross] < (c - a) * (pz[cross] - b) / (e - b) + a
    return np.where(inside, -d, d)


def outline(items, number):
    """面狀圖徵的外圈;由好幾段組成的關係依端點接起來。"""
    if ("way", number) in items:
        return [(p["lat"], p["lon"]) for p in items["way", number]["geometry"]]
    parts = [[(p["lat"], p["lon"]) for p in m["geometry"]] for m in items["relation", number]["members"] if m["role"] == "outer"]
    line = parts.pop(0)
    while line[0] != line[-1]:
        k = next((i for i, p in enumerate(parts) if line[-1] in (p[0], p[-1])), None)
        if k is None:
            fail(f"關係 {number} 的外圈沒有接起來")
        p = parts.pop(k); line += (p if p[0] == line[-1] else p[::-1])[1:]
    return line


def trace_lake(grid, outline, inset, level=None):
    """高山湖:測繪輪廓是滿水時的湖盆,水面往內縮 inset,露出一圈乾湖岸。回傳湖盆輪廓、水面輪廓與水面高程。
    小水池在 20 公尺網格上看不出平的水面,由 level 指定。"""
    x, z = np.array(outline[:-1], float).T
    cx, cz = x.mean(), z.mean(); turn = np.arctan2(z - cz, x - cx); order = np.argsort(turn)
    angles = np.radians(np.arange(-180, 180, 5))
    radius = np.interp(angles, turn[order], np.hypot(x - cx, z - cz)[order], period=2 * np.pi)
    for _ in range(2):
        radius = (np.roll(radius, 1) + radius * 2 + np.roll(radius, -1)) / 4
    around = lambda r: [[round(float(v), 2) for v in p] for p in zip(cx + np.cos(angles) * r, cz + np.sin(angles) * r)]
    basin = around(radius)
    if level is not None:
        return basin, around(radius - inset), level
    row, col = np.mgrid[:grid.shape[0], :grid.shape[1]]
    flat = grid.ravel()[outside(col.ravel() * float(CELL), row.ravel() * float(CELL), basin) < -8]
    if len(flat) < 8 or np.ptp(flat) > 3:
        fail("湖面不是平的,高程可能不對")
    return basin, around(radius - inset), round(float(np.median(flat)) - 0.9, 2)


def dig_lake(heights, px, pz, lake, bank=0.0):
    """湖盆:水面以下往中央變深,乾湖岸緩緩升高,再接回山坡。bank 公尺內的岸不低於水面,補上網格看不出的池岸。"""
    basin, _, level, inset = lake
    away = np.full(len(px), np.inf)
    (x0, z0), (x1, z1) = np.min(basin, 0) - 60, np.max(basin, 0) + 60
    near = (px > x0) & (px < x1) & (pz > z0) & (pz < z1)
    away[near] = outside(px[near], pz[near], basin)
    shore = level + (away + inset) * 0.09
    floor = np.maximum(level + (away + inset) * 0.3, level - 5)
    rim = level + inset * 0.09
    t = np.clip((away - bank) / 12, 0, 1); rim = rim + np.clip(away, 0, bank) * 0.06
    return np.where(away < -inset, floor, np.where(away < 0, shore, np.maximum(heights, rim) * (1 - t) + heights * t)), away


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
    def trace(coords):
        x, z = local(*np.array(coords).T)
        keep = np.r_[True, np.hypot(np.diff(x), np.diff(z)) > 0.01]
        return x[keep], z[keep]

    def way(number):
        return [(p["lat"], p["lon"]) for p in items["way", number]["geometry"]]

    if "gap" in config:
        grid = fill_gap(grid, load_surface(config["gap"]["surface"], config["bounds"], grid.shape), *trace(way(config["gap"]["way"])), config["gap"]["levels"])

    def walk(via):
        """依序經過 via 各節點的最短路;不走禁行的路段。"""
        links = {}
        for (kind, _), e in items.items():
            if kind == "way" and "highway" in e["tags"] and e["tags"].get("access") != "no":
                for (a, p), (b, q) in zip(zip(e["nodes"], e["geometry"]), zip(e["nodes"][1:], e["geometry"][1:])):
                    p, q = (p["lat"], p["lon"]), (q["lat"], q["lon"])
                    size = float(np.hypot(*np.subtract(local(*p), local(*q))))
                    links.setdefault(a, []).append((size, b, p, q)); links.setdefault(b, []).append((size, a, q, p))
        spot = {n: (p["lat"], p["lon"]) for (kind, _), e in items.items() if kind == "way" for n, p in zip(e["nodes"], e["geometry"])}
        for a, b in config.get("links", []):   # 測繪資料沒有的直接連接,優先走
            links[a].append((0.0, b, spot[a], spot[b])); links[b].append((0.0, a, spot[b], spot[a]))
        line = []
        for start, goal in zip(via, via[1:]):
            best, back, queue = {start: 0.0}, {}, [(0.0, start)]
            while queue:
                cost, node = heapq.heappop(queue)
                if node == goal or cost > best[node]:
                    continue
                for size, other, p, q in links.get(node, []):
                    if cost + size < best.get(other, np.inf):
                        best[other] = cost + size; back[other] = (node, p, q)
                        heapq.heappush(queue, (cost + size, other))
            if goal not in back:
                fail(f"節點 {start} 與 {goal} 之間沒有可走的路")
            part, node = [], goal
            while node != start:
                node, p, q = back[node]; part[:0] = [p, q]
            line += part
        return line

    def survey(info, x, z, marks, start=None):
        """依里程標示校正一條線,並取樣成等距的點。start:支線在岔路上的起點 (x, z, 高程)。"""
        s = np.r_[0, np.cumsum(np.hypot(np.diff(x), np.diff(z)))]
        points = [(0.0, 0.0, "岔路")] if start else []
        for km, node, name in sorted(marks, key=lambda m: m[0]):
            if node is None:   # 線的終點
                points.append((km, float(s[-1]), name))
                continue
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
        raw = sample(grid, tx, tz)
        s = q - q[0]
        bores = [tuple(np.interp([f["from"], f["to"]], kms, dist) - q[0]) for f in config["features"] if f["kind"] == "tunnel" and f["line"] == info["id"]]
        for a, b in bores:   # 隧道裡是平直的,不隨山頭起伏
            on = (s > a) & (s < b)
            raw[on] = np.interp(s[on], [a, b], np.interp([a, b], s, raw))
        if start:   # 起點高程接上主線,差距在 60 m 內消掉
            raw = raw + (start[2] - raw[0]) * np.exp(-s / 20)
        km, h, spans = np.interp(q, dist, kms), smooth_profile(raw, info["max_grade"]), []
        for a, b, c, d, rise in info.get("lifts", []):   # 平滑會磨掉的尖峰與人工平台:a 到 b 升高 rise,c 到 d 降回來
            t = np.interp(km, [a, b, c, d], [0, 1, 1, 0])
            h = h + rise * t * t * (3 - 2 * t)
        for f in config["features"]:
            if f["kind"] in ("suspension", "steel_bridge") and f["line"] == info["id"]:   # 吊橋的橋面是直線
                a, b = np.interp([f["from"], f["to"]], km, s)
                on = (s > a) & (s < b)
                h[on] = np.interp(s[on], [a, b], np.interp([a, b], s, h)); spans.append((a, b))
        for a, b in bores:
            on = (s > a) & (s < b)
            h[on] = np.interp(s[on], [a, b], np.interp([a, b], s, h))
        return info | {"x": tx, "z": tz, "s": s, "km": km, "raw": raw, "h": h, "spans": spans, "bores": bores}

    def marks_of(line, milestones):
        return ([(float(km), node, f"{km}K 里程樁") for km, node in milestones.items()]
                + [(p["km"], None if p.get("line_end") else p["osm"], p["name"]) for p in config["places"] if "osm" in p and p.get("line", "main") == line])

    main_line = survey(config["main"], *trace(walk(config["main"]["via"]) if "via" in config["main"] else chain([way(w) for w in config["main_ways"]])), marks_of("main", config["milestones"]))
    lines = {"main": main_line}
    place_by_id = {p["id"]: p for p in config["places"]}
    for side in config["side_lines"]:
        origin = place_by_id[side["from"]]; parent = lines[origin.get("line", "main")]   # 支線也能由另一條支線分出,資料中排在它後面
        c = float(np.interp(origin["km"], parent["km"], parent["s"]))
        sx, sz, sh = (float(np.interp(c, parent["s"], parent[w])) for w in "xzh")
        if "path" in side:   # 沒有測繪資料,依地形推估的 TWD97 座標
            x, z = np.array(side["path"], float).T; x, z = x - e0, n1 - z
        else:
            x, z = trace(walk(side["via"]) if "via" in side else way(side["way"]))
        if np.hypot(x[-1] - sx, z[-1] - sz) < np.hypot(x[0] - sx, z[0] - sz):
            x, z = x[::-1], z[::-1]
        if np.hypot(x[0] - sx, z[0] - sz) > MAX_OFFSET:
            fail(f"{side['name']} 沒有接到岔路")
        if np.hypot(x[0] - sx, z[0] - sz) > 0.01:
            x, z = np.r_[sx, x], np.r_[sz, z]
        lines[side["id"]] = survey(side, x, z, marks_of(side["id"], side["milestones"]), (sx, sz, sh))

    ropes = {i: terrace(lines[f["line"]], f) for i, f in enumerate(config["features"]) if f["kind"] == "rope"}   # features 的索引 → 岩壁

    roads = {i: roadside(f, trace(way(f["way"])), lines[f["line"]], grid)
             for i, f in enumerate(config["features"]) if f["kind"] == "roadside"}   # features 的索引 → 登山口旁的公路

    # 建物放在路旁較平緩的一側,朝向步道
    pads = []
    for b in config["buildings"]:
        place = place_by_id[b["at"]] | {k: b[k] for k in ("km", "line") if k in b}; line = lines[place.get("line", "main")]   # 也可以指定離地標不遠的里程
        if "lat" in b and "offset" not in b:   # 有實際座標的建物,高程比旁邊的步道高 rise
            x, z = (float(q) for q in local(b["lat"], b["lon"]))
            along = nearest(x, z, line["x"], line["z"], line["s"])[1][0]
            y = float(np.interp(along, line["s"], line["h"])) + b["rise"] if "rise" in b else float(sample(grid, x, z))
            pads.append({"at": b["at"], "kind": b["kind"], "radius": b["radius"], "x": round(x, 2), "y": round(y, 2), "z": round(z, 2), "facing": b["facing"]})
            continue
        c = float(np.interp(place["km"], line["km"], line["s"]))
        v = lambda w, s: float(np.interp(s, line["s"], line[w]))
        dx, dz = v("x", c + 3) - v("x", c - 3), v("z", c + 3) - v("z", c - 3)
        nx, nz = -dz / np.hypot(dx, dz), dx / np.hypot(dx, dz)
        y = v("h", c)
        spots = [(v("x", c) + nx * b["offset"] * k, v("z", c) + nz * b["offset"] * k, k) for k in (1, -1)]
        # 平台不可壓到步道的其他彎道
        clear = lambda q: min(nearest(q[0], q[1], l["x"], l["z"], l["s"])[0][0] for l in lines.values())
        if "side" in b:   # 1 為前進方向的右側
            x, z, k = next(q for q in spots if q[2] == b["side"])
        elif "lat" in b:   # 知道在路的哪一側
            real = local(b["lat"], b["lon"])
            x, z, k = min(spots, key=lambda q: float(np.hypot(q[0] - real[0], q[1] - real[1])))
        else:
            x, z, k = min(spots, key=lambda q: abs(float(sample(grid, q[0], q[1])) - y) + 20 * max(0, b["offset"] - 0.5 - clear(q)))
        pads.append({"at": b["at"], "kind": b["kind"], "radius": b["radius"], "x": round(x, 2), "y": round(y, 2), "z": round(z, 2),
                     "facing": [round(-nx * k, 3), round(-nz * k, 3)]})

    for b, pad in zip(config["buildings"], pads):
        if b.get("natural"):   # 樹與岩塊長在原地,不整平
            pad["natural"] = True
        if "clear" in b:   # 周圍沒有大樹的範圍
            pad["clear"] = b["clear"]
        pad |= {k: b[k] for k in ("named", "text", "wall", "blocks") if k in b}

    towers = {}   # features 的索引 → 岩塔
    for i, f in enumerate(config["features"]):
        if f["kind"] == "tower":
            x, z = (float(v) for v in at(f["peak"]))
            ring, radius, foot = trace_tower(grid, x, z, f["level"], f["talus"], lines[f["line"]], (f["from"], f["to"]))
            top = next(p["height"] for p in config["peaks"] if p["osm"] == f["peak"])
            towers[i] = {"ring": ring, "top": [round(x, 2), top, round(z, 2)], "shape": (x, z, radius, foot, f["talus"]), "part": f}

    for f in config["features"]:   # 路線不經過、但遠處看得到的公路:每條是 [路, 起點節點, 迄點節點]
        if f["kind"] == "far_road":
            f["paths"] = []
            for number, start, goal in f.pop("ways"):
                nodes = items["way", number]["nodes"]; i, j = nodes.index(start), nodes.index(goal)
                x, z = trace(way(number)[min(i, j):max(i, j) + 1])
                f["paths"].append([[round(float(a), 1), round(float(b), 1)] for a, b in zip(x, z)])

    stones = {}   # 路旁用石頭排的字:features 的索引 → 整平的範圍,字的上緣朝向 facing
    for i, f in enumerate(config["features"]):
        if f["kind"] == "stones":
            line = lines[f["line"]]; c = float(np.interp((f["from"] + f["to"]) / 2, line["km"], line["s"]))
            v = lambda w, s: float(np.interp(s, line["s"], line[w]))
            dx, dz = v("x", c + 8) - v("x", c - 8), v("z", c + 8) - v("z", c - 8); size = np.hypot(dx, dz)
            x, z = v("x", c) - dz / size * f["offset"], v("z", c) + dx / size * f["offset"]
            gx, gz = (float(q) for q in at(f["facing"])); far = np.hypot(gx - x, gz - z)
            stones[i] = {"at": [round(x, 2), round(z, 2)], "up": [round((gx - x) / far, 3), round((gz - z) / far, 3)], "y": v("h", c)}

    lakes = {}   # features 的索引 → 湖
    for i, f in enumerate(config["features"]):
        if f["kind"] == "lake":
            lakes[i] = (*trace_lake(grid, list(zip(*trace(way(f["osm"])))) , f["inset"], f.get("level")), f["inset"])

    def cover(px, pz):
        """隧道口上方的覆土:粗網格把洞口附近的山坡拉低了,補到高過拱頂。"""
        top = np.full(len(px), -np.inf)
        for line in lines.values():
            for a, b in line["bores"]:
                ends = np.array([[np.interp(v, line["s"], line[w]) for w in "xzh"] for v in (a, b)])
                way = ends[1, :2] - ends[0, :2]; size = np.hypot(*way); way /= size
                along = (px - ends[0, 0]) * way[0] + (pz - ends[0, 1]) * way[1]; off = np.abs((pz - ends[0, 1]) * way[0] - (px - ends[0, 0]) * way[1])
                roof = np.interp(along, [0, size], ends[:, 2]) + MOUND - np.maximum(off - 5, 0) * 0.65
                top = np.where((along > 3) & (along < size - 3), np.maximum(top, roof), top)
        return top

    # 細分步道附近的格子並修出路面
    rows, cols = grid.shape
    cx, cz = np.meshgrid((np.arange(cols - 1) + .5) * CELL, (np.arange(rows - 1) + .5) * CELL)
    d = np.full(cx.shape, np.inf)
    for line in lines.values():
        d = np.minimum(d, nearest_within(cx.ravel(), cz.ravel(), line, 100.0)[0].reshape(d.shape))
    for road in roads.values():
        d = np.minimum(d, nearest_within(cx.ravel(), cz.ravel(), road, 100.0)[0].reshape(d.shape))
    for tower in towers.values():   # 岩塔周圍整片細分
        x, z, radius, _, talus = tower["shape"]
        d[np.hypot(cx - x, cz - z) < radius.max() + talus + CELL * 1.5] = 0
    for lake in lakes.values():   # 湖與湖岸整片細分
        d[outside(cx.ravel(), cz.ravel(), lake[0]).reshape(d.shape) < 45] = 0
    fine = np.argwhere(d < BAND + CELL)          # (列, 欄)
    offs = np.arange(SUB + 1) * CELL / SUB
    fx = fine[:, 1, None, None] * CELL + offs[None, None, :]
    fz = fine[:, 0, None, None] * CELL + offs[None, :, None]
    fx, fz = np.broadcast_arrays(fx, fz)
    base = np.maximum(sample(grid, fx.ravel(), fz.ravel()), cover(fx.ravel(), fz.ravel()))
    for i, lake in lakes.items():
        base = dig_lake(base, fx.ravel(), fz.ravel(), lake, 8.0 if "level" in config["features"][i] else 0.0)[0]
    for tower in towers.values():
        base, away = lower_talus(base, fx.ravel(), fz.ravel(), tower["shape"])
        # 步道與岩腳之間是平的,不留一條溝;兩端漸漸接回碎石坡。
        part = tower["part"]; line = lines[part["line"]]
        a, b = np.interp([part["from"], part["to"]], line["km"], line["s"])
        off, along = nearest_within(fx.ravel(), fz.ravel(), line, 24.0)
        near = np.isfinite(off) & (along > a - 15) & (along < b + 15) & (away > -12)
        beside = [np.interp(along[near], line["s"], line[w]) for w in "xz"]
        inner = away[near] < lower_talus(np.zeros(near.sum()), *beside, tower["shape"])[1] + 1
        ends = np.clip((np.minimum(along[near] - a, b - along[near]) + 15) / 20, 0, 1)
        level = np.interp(along[near], line["s"], line["h"]) - 0.1
        base[near] = np.where(inner, base[near] + (level - base[near]) * ends, base[near])
    if "--no-carve" in sys.argv:
        carved = base
    else:
        dd = np.full(base.shape, np.inf); target = base.copy(); core = np.full(base.shape, CORE); steep = np.zeros(base.shape)
        for line in lines.values():   # 主線在前;同樣近時以主線為準
            off, along = nearest_within(fx.ravel(), fz.ravel(), line, 150.0)
            for a, b in line["bores"]:
                off[(along > a + 0.5) & (along < b - 0.5)] = np.inf
            closer = off < dd - 0.01
            wide = np.zeros(len(line["km"]))
            for part in config["sections"]:
                if part["line"] == line["id"] and part["surface"] in ROADS:
                    wide[(line["km"] >= part["from"]) & (line["km"] <= part["to"])] = ROADS[part["surface"]]
            core[closer] = CORE + np.interp(along[closer], line["s"], wide)
            cut = np.zeros(len(line["s"]))   # 開在陡坡上的路段,兩端各 60 m 漸變
            for part in config.get("cuts", []):
                if part["line"] == line["id"]:
                    a, b = np.interp([part["from"], part["to"]], line["km"], line["s"])
                    cut = np.maximum(cut, np.clip(np.minimum(line["s"] - a, b - line["s"]) / 60, 0, 1))
            steep[closer] = np.interp(along[closer], line["s"], cut)
            dd[closer] = off[closer]; target[closer] = np.interp(along[closer], line["s"], line["h"]) - 0.15
            for a, b in line["spans"]:   # 吊橋下是溪溝
                under = closer & (along > a) & (along < b)
                target[under] = np.minimum(base[under], target[under] - GULLY * np.sin(np.pi * (along[under] - a) / (b - a)))
        for i, road in roads.items():
            off, along = nearest_within(fx.ravel(), fz.ravel(), road, 60.0)
            closer = off < dd - 0.01
            core[closer] = config["features"][i]["half"] + 1.5; steep[closer] = 0
            dd[closer] = off[closer]; target[closer] = np.interp(along[closer], road["s"], road["h"]) - 0.15
        # 內側切成山壁、外側陷落成懸崖,到細分範圍的邊緣回到原地形;平坦處不變。
        out = np.clip(dd - core, 0, None)
        lean = np.clip((base - target) / np.maximum(dd, 1) / 0.35, -1, 1)
        shape = np.clip(out / CUT_EDGE, 0, 1) * np.clip((BAND - 4 - dd) / (BAND - 4 - CORE - ROAD - CUT_EDGE), 0, 1)
        base = base + steep * lean * np.where(lean > 0, CUT_WALL, CUT_DROP) * shape
        width = np.clip(np.abs(target - base) * 1.4, 3, BAND - CORE)
        width = width * (1 - steep) + np.minimum(width, CUT_EDGE) * steep
        t = np.clip((dd - core) / width, 0, 1)
        carved = target * (1 - t) + base * t
        for b, pad in zip(config["buildings"], pads):   # 建物的平台
            if pad.pop("natural", False) or b.get("flat") is False:   # 立在原來的山坡上
                continue
            off = np.hypot(fx.ravel() - pad["x"], fz.ravel() - pad["z"])
            t = np.clip((off - pad["radius"] - 3) / 8, 0, 1)
            t[dd < 1.0] = 1.0
            if pad["kind"] in ("station", "yakou_lot"):   # 平台與步道不等高,靠步道側漸變
                t = np.maximum(t, 1 - np.clip((dd - CORE) / 4, 0, 1))
            carved = (pad["y"] - 0.1) * (1 - t) + carved * t
            if pad["kind"] == "mud_pond":   # 水窪:中央低下去,水面在平台以下 0.3 公尺(見 TrailWorks._mud_pond)
                carved -= 0.75 * np.clip(1 - (off / pad["radius"]) ** 2, 0, 1) * (dd > 2.0)
        for i, road in roads.items():   # 公路的山側切到路面以下,不讓邊坡與平台蓋住柏油
            off, along = nearest_within(fx.ravel(), fz.ravel(), road, 60.0)
            near = np.isfinite(off)
            carved[near] = np.minimum(carved[near], np.interp(along[near], road["s"], road["h"]) - 0.2 + np.clip(off[near] - config["features"][i]["half"] - 4.0, 0, None) * 1.2)
        for i, spot in stones.items():   # 往字的上緣微微升高,走近時看得到整排字
            px, pz = fx.ravel() - spot["at"][0], fz.ravel() - spot["at"][1]
            t = np.clip((np.hypot(px, pz) - config["features"][i]["radius"]) / 8, 0, 1)
            t = np.maximum(t, 1 - np.clip((dd - CORE) / 2, 0, 1))
            carved = (spot["y"] + 0.1 + 0.16 * (px * spot["up"][0] + pz * spot["up"][1])) * (1 - t) + carved * t
        carved = expose_trail(carved, fine, grid.shape, list(lines.values()))
    u16 = lambda a: np.round(np.asarray(a) * SCALE).astype("<u2").tobytes()
    out = ROOT / "data" / config["id"]; out.mkdir(parents=True, exist_ok=True)
    (out / "terrain.bin").write_bytes(
        np.array([cols, rows, CELL, SUB, len(fine), SCALE], "<i4").tobytes() + u16(grid)
        + fine[:, ::-1].astype("<u2").tobytes() + u16(carved))

    def where(place):
        line = lines[place.get("line", "main")]
        return line, float(np.interp(place["km"], line["km"], line["s"]))

    places = []
    for p in config["places"]:
        line, c = where(p)
        item = {k: p[k] for k in ("id", "name", "km", "kind")} | {"line": p.get("line", "main")}
        item["elevation"] = round(float(np.interp(c, line["s"], line["h"])))
        item |= {"approximate": "osm" not in p, "fork": p["kind"] == "fork" or p.get("fork", False),
                 "start": p.get("start", False), "goal": p.get("goal", False), "exit": p.get("exit", False),
                 "peak": p.get("peak", False)} | ({"hut": True} if p.get("hut") else {}) | ({k: p[k] for k in ("height", "english") if k in p}) | {k: True for k in ("boulder", "trig", "foot", "slant_frame", "plate", "green") if p.get(k)}
        places.append(item)

    def segment(line, a, b, ends, up, down):
        inner = (line["s"] > a + .5) & (line["s"] < b - .5)
        pts = [[round(float(np.interp(v, line["s"], line[w])), 2) for w in "xhz"] + [round(float(np.interp(v, line["s"], line["km"])), 4)]
               for v in np.r_[a, line["s"][inner], b]]
        return {"from": ends["from"], "to": ends["to"], "line": line["id"], "minutes": up, "minutes_back": down, "points": pts}

    segments = [segment(main_line, where(place_by_id[g["from"]])[1], where(place_by_id[g["to"]])[1], g,
                        g["up"], g.get("down") or round(g["up"] * config["down_ratio"], 2)) for g in config["segments"]]
    for side in config["side_lines"]:
        line = lines[side["id"]]
        for g in side.get("segments", [side]):   # 支線也可以分成幾段,各有時間
            a = 0.0 if g["from"] == side["from"] else where(place_by_id[g["from"]])[1]
            segments.append(segment(line, a, where(place_by_id[g["to"]])[1] if g is not side else line["s"][-1], g, g["up"], g["down"]))
    branches = []
    for b in config["branches"]:
        line, c = where(place_by_id[b["at"]]); bx, bz = (np.interp(c, line["s"], line[w]) for w in "xz")
        if "toward" in b:
            gx, gz = at(b["toward"])
        else:   # 取支線離岔路約 100 m 處的方向
            wx, wz = (lines[b["line"]]["x"], lines[b["line"]]["z"]) if "line" in b else trace(way(b["toward_way"]))
            r = np.hypot(wx - bx, wz - bz); k = np.abs(r - 100).argmin(); gx, gz = wx[k], wz[k]
        ln = np.hypot(gx - bx, gz - bz)
        branches.append({k: b[k] for k in ("at", "name", "open", "line") if k in b}
                        | {"direction": [round(float((gx - bx) / ln), 3), round(float((gz - bz) / ln), 3)]})
    route = {"id": config["id"], "name": config["name"]} | ({"treeline": config["treeline"]} if "treeline" in config else {}) | ({"strata": True} if config.get("strata") else {}) | {"lines": [{"id": i, "name": line["name"]} | ({"approximate": True} if line.get("approximate") else {}) | ({"restart": line["restart"]} if "restart" in line else {}) for i, line in lines.items()],
             "places": places,
             "sections": config["sections"], "scrub": config.get("scrub", []), "groves": config.get("groves", []), "cuts": config.get("cuts", []), "features": [({k: v for k, v in f.items() if k not in ("peak", "level", "talus")} | {k: towers[i][k] for k in ("ring", "top")} if i in towers
                                      else f | {"walls": ropes[i]} if i in ropes
                                      else {k: v for k, v in f.items() if k not in ("way", "reach", "behind")} | {"path": [[round(float(v), 2) for v in p] for p in zip(roads[i]["x"], roads[i]["h"], roads[i]["z"])]} if i in roads
                                      else {k: v for k, v in f.items() if k not in ("offset", "facing")} | {k: stones[i][k] for k in ("at", "up")} if i in stones
                                      else {k: v for k, v in f.items() if k not in ("osm", "inset")} | {"ring": lakes[i][1], "basin": lakes[i][0], "level": lakes[i][2]} if i in lakes else f)
                          | {"approximate": "osm" not in f} for i, f in enumerate(config["features"])], "buildings": pads, "segments": segments, "branches": branches}
    if "screes" in config:   # 測繪到的崩壁範圍,只供地表著色
        route["screes"] = [{"pale": s.get("pale", False), "ring": [[round(float(v)) for v in p] for p in zip(*local(*np.array(outline(items, s["osm"])).T))]} for s in config["screes"]]
    route["peaks"] = []   # 辨識山頭用,高程取現場標示
    for peak in config["peaks"]:
        x, z = at(peak["osm"])
        route["peaks"].append({"name": peak["name"], "x": round(float(x), 1), "y": peak["height"], "z": round(float(z), 1)})
    text = json.dumps(route, ensure_ascii=False, separators=(",", ":")).replace('{"', '\n{"')
    (out / "route.json").write_text(text.strip() + "\n", "utf-8", newline="\n")

    for line in lines.values():
        grade = np.abs(np.diff(line["h"])) / np.diff(line["s"])
        print(f"{line['name']} {line['s'][-1]:.0f} m,{line['h'][0]:.0f} → {line['h'][-1]:.0f} m;最大坡度 {grade.max():.0%};"
              f"與原地形最大差 {np.abs(line['h'] - line['raw']).max():.1f} m")
    print(f"細分格 {len(fine)}")


if __name__ == "__main__":
    main()
