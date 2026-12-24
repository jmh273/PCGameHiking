# hiking-gear Specification

## Purpose

定義行前如何選擇裝備、重量上限與負重的影響,以及途中如何使用裝備,讓攜帶什麼成為真正的取捨,而不是每一樣都帶最安全。

## Requirements

### Requirement: 行前準備
出發前遊戲 SHALL 同時顯示兩天預報、12 種可選裝備、各自重量與目前總重。

#### Scenario: 選擇裝備
- **WHEN** 玩家增加一公升水
- **THEN** 總重立即增加 1.0 公斤

### Requirement: 重量上限
裝備總重 SHALL 不超過 8 公斤。12 種裝備全部帶滿 MUST 超過上限。

#### Scenario: 超過上限
- **WHEN** 加入某項裝備會超過 8 公斤
- **THEN** 該項的增加按鈕停用

### Requirement: 負重影響
負重越重,行走 SHALL 越慢,體力消耗越多。

#### Scenario: 輕裝與重裝
- **WHEN** 在相同天氣下分別帶 2 公斤與 8 公斤,以正常步調走到排雲山莊
- **THEN** 重裝較晚抵達,且剩餘體力較少

### Requirement: 穿脫
途中玩家 SHALL 能穿脫有攜帶的保暖外套與雨衣。沒有攜帶的項目 MUST NOT 能使用。

#### Scenario: 沒帶雨衣
- **WHEN** 玩家沒有攜帶雨衣
- **THEN** 雨衣按鈕停用

### Requirement: 每項裝備都有作用
每種裝備 SHALL 在至少一種情況下改善結果,並在行前準備中以短句說明。

#### Scenario: 逐項比較
- **WHEN** 在該裝備適用的情況下,比較有帶與沒帶
- **THEN** 有帶時,對應的狀態較好

### Requirement: 沒有固定最佳解
在各種天氣下,SHALL 不存在一套裝備與走法永遠優於其他選擇。

#### Scenario: 批次模擬
- **WHEN** 以至少 4 套策略、玩家的步調各模擬 200 種天氣
- **THEN** 每套策略都在部分天氣中不是最好,且沒有任何策略全部成功
