# Proposal

## Why

使用者要一個設定頁,先放手錶連線,之後陸續增加其他項目。

## What Changes

- 主選單新增「設定」,手錶連線與畫質移進去,主選單不再各放一顆按鈕。
- 每項一列:名稱、選項、狀態。

## Capabilities

### New Capabilities

### Modified Capabilities

- `app-shell`:新增設定頁,畫質切換改在設定頁。

## Impact

- `scenes/settings_page.tscn`、`scripts/settings_page.gd`(新增)、`scenes/main_menu.tscn`、`scripts/main_menu.gd`、`scripts/smoke.gd`。
