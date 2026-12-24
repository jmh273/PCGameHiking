# Spec Delta

## Purpose

讓玩家在步道旁的涼亭坐下休息、躲避風雨。

## ADDED Requirements

### Requirement: 走進涼亭
在孟祿亭或白木林休憩亭附近時,玩家 SHALL 能選擇進涼亭休息;角色 MUST 由步道走進亭內並坐在長椅上。離開或選擇步調、按前進時,角色 SHALL 走回步道再繼續。

#### Scenario: 進去坐下
- **WHEN** 玩家在孟祿亭附近選擇「進涼亭休息」
- **THEN** 角色走進亭內坐下,里程停在孟祿亭

#### Scenario: 休息後繼續
- **WHEN** 坐著時選擇正常步調
- **THEN** 角色先走回步道,再以正常步調前進

#### Scenario: 附近沒有涼亭
- **WHEN** 角色不在涼亭附近
- **THEN** 不顯示休息的選項

### Requirement: 休息的效果
坐在亭內時 MUST NOT 受風雨影響,體力恢復 SHALL 比站在步道上快。

#### Scenario: 雨中休息
- **WHEN** 下雨時在亭內與在步道上各停留 60 分鐘
- **THEN** 亭內的體力恢復較多,衣物不會變濕
