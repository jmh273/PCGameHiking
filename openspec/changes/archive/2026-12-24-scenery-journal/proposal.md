# Proposal

## Why

遊戲的規則紮實,但中段走路時沒有事可看、可做,走完也不留下任何東西。使用者希望玩家記得的是「風景真美,還想再走」,並指出步道上的登山客太多。

## What Changes

- 沿途有約 50 個可觀察的風光(山景、植物、動物、地質、天象、人文),依真實遊記整理成原創短描述;有些只在特定時段或天氣出現。
- 玩家可以停下觀察、辨識遠方山頭、拍照。
- 主選單新增「登山日誌」,跨行程保留看過的風光、走過的行程與照片;還沒看過的只提示在哪裡、什麼時候。
- 排雲山莊可以選 02:30 起床,才有機會在主峰看日出。
- 登山客大幅減少:玩家附近同時最多 2 人,休息地點各 1 到 2 人。

不做:動物與花的 3D 模型、季節、聲音、觀察加分。

## Capabilities

### New Capabilities

- `scenery-journal`:沿途風光的觀察與描述、辨識山頭、拍照與登山日誌。

### Modified Capabilities

- `trail-scenery`:其他登山客的人數。
- `app-shell`:主選單加上「登山日誌」。
- `hiker-condition`:山莊過夜可選起床時間。

## Impact

- 新增 `data/yushan/sights.json`、`docs/yushan-sights.md`(出處)、`rules/sightings.gd`、`rules/peak_finder.gd`、日誌的程式與畫面。
- 修改 `crowd.gd`、`hud`、`trail_game`、`main_menu`、`expedition.gd`、`route.json` 與產生它的工具(加上山頭座標)。
- 使用者資料夾多出 `journal.json` 與 `photos\`。
- 分數與批次模擬不變。
