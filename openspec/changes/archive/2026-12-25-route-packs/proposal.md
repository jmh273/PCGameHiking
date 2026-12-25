# Proposal

## Why

路線寫死在主程式裡,加一條路線就要改程式並重發整個遊戲。使用者要把路線與主程式分開,並能用匯入的方式加入。

## What Changes

- 路線做成獨立的路線包(zip),只含資料;執行檔不再內含路線。
- 三條現有路線放在遊戲資料夾的 `routes\`,解壓縮後就能玩。
- 選路線的地方可以匯入與移除路線。

不包含:由 GPX 產生路線、線上下載路線、路線包自帶 3D 模型。

## Capabilities

### New Capabilities

- `route-packs`:路線包的內容、檢查、匯入與移除。

### Modified Capabilities

- `route-selection`:路線清單來自已安裝的路線包。
- `app-shell`:資料來源頁包含已安裝路線的來源。
- `windows-release`:產物附路線包,執行檔不含路線。
- `scenery-journal`:日誌只列出已安裝的路線。

## Impact

- `rules/route_pack.gd`、`tools/pack_routes.gd`(新增)、`rules/mountains.gd`、`scripts/route_picker.gd`、讀取路線的各處、建置與冒煙腳本。
- 風光照片由 `assets/sights/` 移到 `data/<id>/photos/`,素材登記拆到 `data/<id>/credits.json`。
