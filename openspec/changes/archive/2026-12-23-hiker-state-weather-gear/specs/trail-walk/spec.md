# Spec Delta

## MODIFIED Requirements

### Requirement: 步調
玩家 SHALL 能選擇停下、慢、正常與快。在沒有負重、狀態與天氣影響時,正常步調的時間等於路段資料;慢 MUST 較久,快 MUST 較短。負重、狀態與天氣造成的減速會再延長時間。

#### Scenario: 正常步調走完全程
- **WHEN** 在沒有負重、狀態與天氣影響時,以正常步調從登山口走到主峰
- **THEN** 遊戲時間經過 410 分鐘

#### Scenario: 停下
- **WHEN** 玩家選擇停下
- **THEN** 位置不變,遊戲時間繼續前進

#### Scenario: 受到減速
- **WHEN** 減速倍率為 1.5,以正常步調從登山口走到主峰
- **THEN** 遊戲時間經過 615 分鐘
