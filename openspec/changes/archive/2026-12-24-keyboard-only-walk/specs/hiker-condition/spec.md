# Spec Delta

## MODIFIED Requirements

### Requirement: 狀態影響速度
體力過低或高山症嚴重時,行走 SHALL 變慢。體力耗盡時 MUST 停下休息,恢復部分體力後才能再走。

#### Scenario: 體力耗盡
- **WHEN** 體力降到 0
- **THEN** 角色停下並顯示「需要休息」,按前進也不動,直到體力恢復到 10
