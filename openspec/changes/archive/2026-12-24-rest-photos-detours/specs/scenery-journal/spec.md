# Spec Delta

## MODIFIED Requirements

### Requirement: 觀察
走進風光的範圍時 SHALL 自動顯示它的照片、名稱與描述,一段時間後自動消失,玩家也能提早關閉。顯示時 MUST NOT 改變步調。同一趟中看過的 MUST NOT 再次出現。範圍重疊時 SHALL 依序顯示。觀察 MUST NOT 改變分數。

#### Scenario: 觀察後繼續
- **WHEN** 以正常步調走進一處風光的範圍
- **THEN** 顯示照片、名稱與描述,角色繼續以正常步調前進

#### Scenario: 第一次看到
- **WHEN** 觀察到日誌裡還沒有的風光
- **THEN** 描述旁標示「新發現」

## ADDED Requirements

### Requirement: 風光照片
每一處風光 SHALL 有一張寫實照片,在途中與登山日誌都能看到。每張照片 MUST 登記作者、來源與允許散布的授權。

#### Scenario: 在日誌查看
- **WHEN** 玩家在登山日誌選擇看過的風光
- **THEN** 顯示它的照片與描述
