# summit-drone Specification

## Purpose

讓玩家登頂後以空拍機環視整個山頂的風光。

## Requirements

### Requirement: 山頂放飛空拍機
角色在任何一座可到達的山頂時,SHALL 能放出空拍機;不在山頂時「起飛」MUST 停用但不隱藏。空拍機 SHALL 從角色手上起飛,鏡頭隨後轉為空拍機的視角,環繞山頂一圈後飛回手上並恢復原本的視角。

#### Scenario: 在主峰放飛
- **WHEN** 晴天白天在玉山主峰選擇「起飛」
- **THEN** 空拍機由手上升空,以空拍機視角環繞山頂 360 度,再回到手上

#### Scenario: 不在山頂
- **WHEN** 角色在排雲山莊
- **THEN** 「起飛」停用

#### Scenario: 提早降落
- **WHEN** 飛行中選擇「降落」
- **THEN** 空拍機飛回手上,恢復原本的視角

#### Scenario: 不撞山
- **WHEN** 在任何一座山頂放飛
- **THEN** 整段航程的鏡頭都在地面之上

### Requirement: 飛行中的限制
飛行中角色 MUST 停在原地,不能行走、掉頭或撤退;仍 SHALL 能拖曳環顧、辨山與拍照。

#### Scenario: 飛行中按步調
- **WHEN** 飛行中選擇步調或按前進鍵
- **THEN** 角色不移動,飛行繼續

### Requirement: 不能飛的天氣
霧、雨、強風或天黑時 MUST NOT 起飛並說明原因;飛行中轉為這些狀況時 SHALL 自動返回。

#### Scenario: 起霧
- **WHEN** 起霧時在山頂選擇「起飛」
- **THEN** 空拍機不起飛,並說明原因

#### Scenario: 飛行中變天
- **WHEN** 環繞途中轉為強風
- **THEN** 空拍機飛回手上
