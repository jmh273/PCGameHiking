# Spec Delta

## ADDED Requirements

### Requirement: 途中改選地點
探索模式途中,玩家 SHALL 能隨時打開地圖改選任何一點,選定後直接到該處;打開地圖時遊戲 MUST 暫停,取消則留在原地。

#### Scenario: 換到北峰
- **WHEN** 玩家在主線上打開地圖,選擇玉山北峰後出發
- **THEN** 角色位於玉山北峰,處於停下狀態

#### Scenario: 取消
- **WHEN** 玩家打開地圖後選擇「返回」或按下 Esc
- **THEN** 角色留在原地,遊戲繼續

#### Scenario: 登山模式
- **WHEN** 在登山模式
- **THEN** 「地圖」停用
