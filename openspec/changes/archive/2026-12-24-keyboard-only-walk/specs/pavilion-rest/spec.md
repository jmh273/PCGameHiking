# Spec Delta

## MODIFIED Requirements

### Requirement: 走進涼亭
在孟祿亭或白木林休憩亭附近時,玩家 SHALL 能選擇進涼亭休息;角色 MUST 由步道走進亭內並坐在長椅上。選擇離開或按前進時,角色 SHALL 走回步道。

#### Scenario: 進去坐下
- **WHEN** 玩家在孟祿亭附近選擇「進涼亭休息」
- **THEN** 角色走進亭內坐下,里程停在孟祿亭

#### Scenario: 休息後繼續
- **WHEN** 坐著時按住前進
- **THEN** 角色先走回步道,再繼續前進

#### Scenario: 附近沒有涼亭
- **WHEN** 角色不在涼亭附近
- **THEN** 不顯示休息的選項
