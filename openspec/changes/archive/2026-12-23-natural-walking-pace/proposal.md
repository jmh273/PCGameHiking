# Proposal

## Why

遊戲時間是現實的 20 倍,畫面也照同樣倍率移動,角色等於每秒跑約 9 公尺。腳步過快,路旁景物一閃而過,看不清楚也不像登山。

## What Changes

- 畫面上走 1 公尺,里程前進 10 公尺;角色以自然的步行速度前進,每步約抵 9 公尺。
- 地標、岔路與里程樁前後照走,中間的路段以短暫淡出淡入略過。
- 步調、行走時間、里程與天氣規則不變,全程所需的現實時間也不變。

## Capabilities

### New Capabilities

無。

### Modified Capabilities

- `trail-walk`:加上自然步行速度與略過路段。

## Impact

`scripts/trail/`(新增距離換算、角色、步道場景)、`scenes/trail_game.tscn`、場景測試、版號 0.6.0。`rules/` 不變。
