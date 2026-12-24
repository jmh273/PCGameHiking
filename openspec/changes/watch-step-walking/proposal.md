# Proposal

## Why

使用者想邊玩邊運動:原地踏步時角色跟著走。手邊有 Garmin fēnix 6X Pro,「虛擬跑步」模式會以藍牙即時送出步頻與心率。

## What Changes

- 新增 `tools/watch_link.py`:連上手錶,把步頻與心率傳給同一台電腦上的遊戲。
- 收到步頻時角色前進,停止踏步就停下;踏得越快走得越快。鍵盤與按鈕照常可用。
- 連線程式放進打包版,由設定頁的「踏步裝置」開關。
- 可以用假的步頻試玩,不需要手錶。

不做(等試玩後再決定):手機當來源、心率影響體力。

## Capabilities

### New Capabilities

- `step-walking`:以踏步控制前進。

### Modified Capabilities

- `route-choice`:岔路沒有選擇時沿主線繼續,支線提示自動消失。

## Impact

- `scripts/trail/step_input.gd`(新增)、`scripts/trail/trail_game.gd`、`scenes/trail_game.tscn`、`tools/watch_link.py`(新增)。
- `scripts/watch_link.gd`、`tools/build_watch.py`(新增)、主選單、打包與檢查腳本;壓縮檔約增加 11 MB。
