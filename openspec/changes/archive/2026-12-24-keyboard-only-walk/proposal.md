# Proposal

## Why

自動、停下與三種速度的按鈕佔位置又要分心操作。使用者要的是直接用鍵盤走,走久了自動接續。

## What Changes

- 拿掉「自動/鍵盤」、「停下」、「慢」、「正常」、「快」按鈕,以及對應的 M、空白鍵、1、2、3。
- 一律用鍵盤走,速度固定為快。
- 連續按住前進 5 秒後自動前進,放開也繼續走,直到再按方向鍵。
- 選岔路、支線或撤退後直接自動前進。
- 岔路與撤退的預估時間改以快的速度計算。
- 快走的體力消耗與高山症增加調低,難度回到能選速度時的水準。

## Capabilities

### Modified Capabilities

- `trail-walk`、`route-choice`、`pavilion-rest`、`hiker-condition`、`summit-drone`、`hiking-gear`

## Impact

- `scripts/trail/hud.gd`、`trail_game.gd`、`scenes/hud.tscn`、`scripts/smoke.gd`、`rules/journey.gd`、`hiker_state.gd`、`strategies.gd`
