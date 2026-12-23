# Proposal

## Why

更新要下載約 60 MB,目前只印一行「Downloading」就沒有動靜。網路慢時,玩家分不出是還在下載還是卡住。

## What Changes

- 下載期間定時印出已下載量、百分比、速度與剩餘時間。
- 連線中斷或久無回應時停止更新,並說明是下載沒有完成。

## Capabilities

### New Capabilities

無。

### Modified Capabilities

- `windows-release`:一鍵更新加上下載進度與中斷處理。

## Impact

`tools/player/update.ps1`、`tools/check_update.ps1`、版號。已安裝的版本要先更新一次,之後的更新才看得到進度。
