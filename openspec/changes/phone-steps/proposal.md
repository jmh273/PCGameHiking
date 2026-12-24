# Proposal

## Why

沒戴手錶時也想用踏步前進,改由放在口袋的手機計步。

## What Changes

- 新增 Android App「行山計步」(`mobile/android/`),以藍牙標準的跑步感測器格式送出步頻。
- 連線程式加上 `--phone`,手錶與手機二選一。
- 以系統計步器算步頻,加速度判斷起步與停下。遊戲的設定頁改為「踏步裝置:關/手錶/手機」。

## Capabilities

### New Capabilities

- `step-walking`:手機作為踏步來源。

### Modified Capabilities

## Impact

- `mobile/`(新增)、`.github/workflows/mobile-release.yml`(新增)、`scripts/settings_page.gd`、`scripts/watch_link.gd`、`scripts/trail/step_input.gd`、`tools/watch_link.py`。
