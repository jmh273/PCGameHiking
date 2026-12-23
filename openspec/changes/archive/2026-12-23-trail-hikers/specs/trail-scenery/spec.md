## ADDED Requirements

### Requirement: 其他登山客
白天步道上 SHALL 有其他登山客上山與下山,休息地點 SHALL 有人停留。登山客 MUST 以自然的速度行走,MUST NOT 與玩家重疊或擋住鏡頭,也 MUST NOT 影響登山規則的結果。

#### Scenario: 白天的主線
- **WHEN** 晴天上午走在主線
- **THEN** 附近有上山與下山的登山客,衣著顏色不同

#### Scenario: 休息的人
- **WHEN** 白天走到孟祿亭、白木林、排雲山莊或主峰
- **THEN** 有登山客站在該處休息

#### Scenario: 入夜
- **WHEN** 晚上走在步道上
- **THEN** 沒有其他登山客

#### Scenario: 壞天氣
- **WHEN** 下雨或強風
- **THEN** 登山客比晴天少
