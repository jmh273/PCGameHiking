# Proposal

## Why

匯入的路線沒有取得新版的方法,新路線也要自己找檔案。使用者要在遊戲裡檢查並直接更新路線。

## What Changes

- 專案改為公開,git 上的 `routes.json` 是已發行路線的清單。
- 選路線的地方可以檢查更新、下載新版與還沒安裝的路線。
- 路線以自己的 tag 發行,發行成功後自動更新清單。

不包含:自動或背景檢查、一次全部更新、下載舊版。

## Capabilities

### New Capabilities

- `route-updates`:清單、檢查、下載與路線發行。

### Modified Capabilities

## Impact

- `routes.json`、`scripts/route_updates.gd`、`tools/route_catalog.py`、`.github/workflows/route-release.yml`(新增)、`scripts/route_picker.gd`、`rules/mountains.gd`。
- 遊戲第一次需要連網,只在玩家按下時連線。
