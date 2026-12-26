# route-choice Specification Delta

## ADDED Requirements

### Requirement: 沒有選擇時沿主線繼續
登山模式在主線的岔路停下後,玩家若仍在踏步、按著前進或原本在自動前進,8 秒內沒有選擇時角色 SHALL 沿主線繼續走,並 MUST 先顯示剩餘秒數。玩家沒有要前進時 MUST NOT 自己走。

#### Scenario: 繼續踏步
- **WHEN** 踏步走到前峰登山口,8 秒內沒有選擇並繼續踏步
- **THEN** 角色沿主線往玉山主峰走

#### Scenario: 停下休息
- **WHEN** 走到前峰登山口後停止踏步
- **THEN** 角色一直停在岔路

### Requirement: 支線提示自動消失
岔路附近的支線提示 SHALL 在顯示 8 秒後消失。

#### Scenario: 沿主線離開岔路
- **WHEN** 在前峰登山口選擇主線後繼續走 8 秒
- **THEN** 「登上玉山前峰」不再顯示
