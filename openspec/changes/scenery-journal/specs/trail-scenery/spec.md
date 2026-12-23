# Spec Delta

## MODIFIED Requirements

### Requirement: 其他登山客
白天步道上 SHALL 偶爾有其他登山客上山與下山,玩家附近同時 MUST NOT 超過 2 位行走的登山客,並會有一段路完全沒有人。休息地點 SHALL 有 1 到 2 人停留。登山客 MUST 以自然的速度行走,MUST NOT 與玩家重疊或擋住鏡頭,也 MUST NOT 影響登山規則的結果。

#### Scenario: 白天的主線
- **WHEN** 晴天上午從登山口走到主峰
- **THEN** 途中會遇到上山與下山的登山客,附近同時不超過 2 位,也有獨自一人的路段

#### Scenario: 休息的人
- **WHEN** 白天走到孟祿亭、白木林、排雲山莊或主峰
- **THEN** 有 1 到 2 位登山客在該處休息

#### Scenario: 入夜
- **WHEN** 晚上走在步道上
- **THEN** 沒有其他登山客

#### Scenario: 壞天氣
- **WHEN** 下雨或強風
- **THEN** 附近最多 1 位行走的登山客
