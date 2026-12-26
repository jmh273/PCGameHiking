# Proposal

## Why

踏步運動時用登山模式會被強制停下甚至待援:一直走不休息,玉山約 30 分鐘體力耗盡、33/40 局待援;步頻 150 時更早,約 25 分鐘。踏得越認真越早結束,與運動的目的相反。探索模式本來就不計狀態,適合改成純運動。

## What Changes

- 「探索模式」改為「健身模式」:持續踏步、看風景,沒有待援或強制停下。
- 天氣照常變化並輕微影響速度;出發前可改選一直晴天,保留只看風景的玩法。
- 走到岔路沿原路線繼續,走到終點自動折返。
- 結束時顯示運動紀錄,並存進登山日誌的「健身」分頁。
- 主選單的兩個模式各加一行短說明。

不做:登山模式的規則不變;不估算熱量消耗,不設定運動目標。

## Capabilities

### New Capabilities

### Modified Capabilities

- `exploration-mode`:改為健身模式。
- `app-shell`:主選單的模式名稱與說明。
- `mountain-weather`:健身模式的減速上限。
- `scenery-journal`:日誌新增健身紀錄。

## Impact

- `rules/workout.gd`(新增)、`rules/journey.gd`、`rules/expedition.gd`、`scripts/trip_setup.gd`、`scripts/explore.gd`、`scripts/journal.gd`、`scripts/journal_page.gd`、`scripts/trail/hud.gd`、`scripts/trail/trail_game.gd`、`scripts/smoke.gd`。
- `scenes/main_menu.tscn`、`scenes/explore.tscn`、`scenes/journal_page.tscn`、`README.md`、`tools/player_readme.txt`。
