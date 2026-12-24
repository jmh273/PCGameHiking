## ADDED Requirements

### Requirement: 自動暫存
登山模式回主選單或關閉視窗時 SHALL 暫存行程,途中也 SHALL 定時暫存。每條路線 MUST 各有一份,互不影響。行程結束後 MUST 清除該路線的暫存。

#### Scenario: 兩條路線各走一半
- **WHEN** 玩家在大霸群峰 12K 離開,再到玉山走到 3K 離開
- **THEN** 兩條路線都能繼續

#### Scenario: 走完
- **WHEN** 行程以下山或待援結束
- **THEN** 該路線沒有「繼續」

### Requirement: 繼續行程
行前準備 SHALL 在所選路線有暫存時顯示「繼續」、時間與里程。繼續後的位置、狀態、裝備、天氣與紀錄 MUST 與離開時相同,接下來的結果 MUST 與沒有中斷時相同。

#### Scenario: 繼續
- **WHEN** 玩家選擇「繼續」
- **THEN** 角色在離開時的位置,時間與狀態相同

#### Scenario: 重新出發
- **WHEN** 所選路線有暫存,玩家選擇「出發」
- **THEN** 先確認才取代暫存

#### Scenario: 暫存讀不懂
- **WHEN** 暫存檔損壞
- **THEN** 不顯示「繼續」,仍可出發
