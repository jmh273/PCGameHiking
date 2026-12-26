# Proposal

## Why

一條路線走完要一個多小時,想先看看有什麼、或給別人看時,沒有快速的方式。各路線的風光已有里程、時段、天氣與說明,可以直接編成短片般的導覽。

## What Changes

- 主選單新增「路線導覽」:選路線後自動播放,3 分鐘以內看完最重要的場景。
- 每一景切到指定的時段、天氣與鏡頭,角色自己往前走,下方顯示名稱、說明與照片。
- 每條路線的導覽都用到 POV、跟隨、空拍機三種視角,最後以空拍機環繞收尾。
- 可以暫停、跳到上一景或下一景、隨時結束。

不做:導覽中看到的風光不記進登山日誌(日誌要自己走到);不輸出影片檔;不配旁白語音。

## Capabilities

### New Capabilities

- `route-tour`:自動播放的路線導覽。

### Modified Capabilities

## Impact

- 新增 `rules/tour.gd`、`data/tours.json`、`scripts/trail/tour_show.gd`、`scenes/tour_show.tscn`。
- 修改 `scripts/trail/trail_game.gd`、`scripts/trail/trail_cut.gd`、`scripts/explore.gd`、`scripts/trail_map.gd`、`scripts/trip_setup.gd`、`scripts/main_menu.gd`、對應場景、`export_presets.cfg`、冒煙檢查與說明文件。
