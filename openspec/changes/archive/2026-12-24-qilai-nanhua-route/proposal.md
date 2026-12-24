# Proposal

## Why

遊戲只有玉山主峰線一條路線。使用者要加入奇萊南華:舊線(屯原登山口起的 0–3K)已崩塌封閉,2026-01-01 起改由雲天宮登山口進入,因此遊戲走新的雲天宮高繞路線,並加上「光被八表」支線。

## What Changes

- 新增「奇萊南華」路線:雲天宮登山口 → 雲天宮高繞 → 在原步道 3K 附近接回能高越嶺道 → 雲海保線所 → 天池山莊 → 天池岔路 → 奇萊南峰(目標)。
- 新增兩條支線:天池岔路 → 南華山(計入登頂)、天池山莊 → 光被八表。
- 屯原舊線只在接回點的指標牌上標為未開放,不能走。
- 行前準備與探索地圖可以選路線,並記住上次的選擇。
- 規則、場景、日誌不再寫死玉山:山莊、目標、出口、林線都由路線資料決定。
- 新景物:吊橋、大崩壁、雲海保線所、天池山莊、雲天宮、高山草坡,以及斷裂後僅存「表」字的光被八表碑。
- 奇萊南華的沿途風光、照片與出處。

不做:南華山直接下到光被八表的連接路(O 型)、尾上山、能高越嶺東段與能高安東軍縱走。

## Capabilities

### New Capabilities

- `route-selection`:選擇要走的路線。

### Modified Capabilities

- `mountain-data`:奇萊南華的地形、路線與里程;吊橋橋面。
- `trail-scenery`:奇萊南華的景物與林線。
- `hiker-condition`:過夜的山莊由路線決定。
- `scenery-journal`:日誌依路線分組。
- `trail-guidance`:封閉的舊線在指標牌上標示。

## Impact

- `tools/build_mountain_data.py`、`data/source/qilai*.json`、`data/qilai/`(新增)、`data/yushan/route.json`(只多山莊標記)。
- `rules/`、`scripts/`、`scenes/prepare.tscn`、`scenes/explore.tscn`、`export_presets.cfg`、`assets/sights/`、`assets/credits.json`。
