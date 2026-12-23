## MODIFIED Requirements

### Requirement: 沿步道自動前進
角色 SHALL 沿目前路線自動前進,玩家 MUST NOT 能離開步道。

#### Scenario: 出發
- **WHEN** 玩家在主選單選擇「開始」
- **THEN** 角色位於塔塔加登山口,面向主峰方向,處於停下狀態

#### Scenario: 抵達端點
- **WHEN** 角色走到玉山主峰或支線的山頂
- **THEN** 角色停在該處,不超出路線

#### Scenario: 回到登山口
- **WHEN** 角色回到塔塔加登山口
- **THEN** 角色停下,行程結束並顯示結算
