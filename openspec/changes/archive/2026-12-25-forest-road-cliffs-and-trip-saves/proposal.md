# Proposal

## Why

使用者指出:大霸路線前段 19 公里的林道應是一邊山壁、一邊懸崖,不是平坦的森林;探索模式要能在途中任意換位置,才看得完整個行程;每條路線要能各自暫存與繼續。

## What Changes

- 大鹿林道東線內側開鑿成山壁、外側陷落成懸崖,部分路段崩落裸露、視野開闊。
- 官方地形留白的觀霧到 4.4K,山坡形狀改用 Copernicus DEM GLO-30,不再是內插出的平地。
- 探索模式可以點下方路線條直接換位置;選到的地方照實際位置顯示,不併到最近的里程樁旁。
- 登山模式離開時自動暫存,每條路線各一份,在行前準備選「繼續」接著走;探索模式各路線記住最後的位置。

## Capabilities

### New Capabilities

- `trip-saves`:行程的暫存與繼續。

### Modified Capabilities

- `trail-scenery`:新增林道的山壁與懸崖。
- `exploration-mode`:途中以路線條換位置、各路線記住位置。
- `mountain-data`:留白區的地形改用開放的表面高程。

## Impact

- `tools/build_mountain_data.py`、`data/daba/`、`data/source/daba.json`、`scripts/trail/`、`scripts/trip_save.gd`(新增)、`scripts/prepare.gd`、`scripts/explore.gd`、`rules/`(快照)。
