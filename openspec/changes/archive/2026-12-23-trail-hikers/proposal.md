# Proposal

## Why

玉山主峰線是熱門步道,但遊戲中從頭到尾只有玩家一人,顯得冷清。

## What Changes

- 步道上有其他登山客上山與下山,衣著顏色各不相同。
- 孟祿亭、白木林、排雲山莊與主峰有人停下來休息。
- 人數依時段、天氣與路線而變:入夜後沒有人,雨天與支線較少。

## Capabilities

### New Capabilities

無。

### Modified Capabilities

- `trail-scenery`:加上其他登山客。

## Impact

新增 `scripts/trail/crowd.gd`,修改 `hiker.gd`、步道場景與測試。只影響畫面,`rules/` 不變。隨 v0.6.0 發佈。
