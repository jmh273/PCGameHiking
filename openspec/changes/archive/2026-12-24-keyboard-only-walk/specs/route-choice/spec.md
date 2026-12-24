# Spec Delta

## ADDED Requirements

### Requirement: 選定後自動前進
選擇岔路方向、支線或撤退的出口後,角色 SHALL 自動前進,玩家能按方向鍵接手。預估時間 MUST 以玩家行走的步調計算。

#### Scenario: 選擇支線
- **WHEN** 在岔路附近選擇「登上玉山前峰」
- **THEN** 不必按住按鍵,角色走上支線

## MODIFIED Requirements

### Requirement: 岔路選擇
走到有開放支線的岔路時,角色 SHALL 自動停下,並列出每個可走方向的目的地、距離與預估時間。未開放的方向 MUST NOT 列入。

#### Scenario: 前峰登山口
- **WHEN** 角色上山走到前峰登山口
- **THEN** 角色停下,列出玉山前峰 0.8K、玉山主峰 8.2K 與塔塔加登山口 2.7K,各附預估時間

#### Scenario: 只有未開放支線的岔路
- **WHEN** 角色走到主南岔路
- **THEN** 角色不停下

#### Scenario: 不選支線
- **WHEN** 停在岔路時直接按前進
- **THEN** 角色照原方向繼續,選項消失
