# Proposal

## Why

使用者試玩後反映:北峰上看不到氣象站;主北岔路往北峰應該是大下坡,走起來卻感覺不到;也想看到接下來要走的路線。實作途中再補充:地形、景物有明顯變化的地方都要保留,否則整段路太平淡。

查證結果:氣象站只有風光照片,場景裡沒有建物。高程與公開 GPS 軌跡相符(見 `docs/yushan-gps-check.md`),但畫面以 1:10 略過中段,約 140 公尺的落差只走到頭尾各約 10 公尺,而且下坡時鏡頭會被身後的坡擋住。

## What Changes

- 北峰依 OSM 的位置與實景照片建造玉山氣象站,含太陽能板、天線、百葉箱與沿路的紅白桿。
- 地形或景物有明顯變化的路段整段走完,不略過:所有橋、岩壁、鐵鍊與鋼棚,路面種類改變處,白木林、之字坡、風口到主峰、碎石坡與北峰頂等。
- 主北岔路往北峰的碎石坡補上鐵鍊。
- 下坡時鏡頭隨坡度抬高或往下看。
- 新增「路線」開關,在場景中標出接下來要走的路。

- 由玉山西峰沿稜線延伸一條短支線到山神祠(西山祠),並建造木造小祠。

不做:修改高程資料。

## Capabilities

### New Capabilities

無。

### Modified Capabilities

- `trail-walk`:有變化的路段整段走完。
- `trail-scenery`:北峰氣象站與山神祠。
- `route-choice`:由支線再分出的支線。
- `trail-guidance`:路線開關。
- `camera-views`:下坡時的鏡頭。

## Impact

- `data/source/yushan.json`、`data/yushan/`(重新產生)、`tools/build_mountain_data.py`。
- `rules/journey.gd`、`scripts/trail/`、`scenes/hud.tscn`、`scenes/trail_game.tscn`。
