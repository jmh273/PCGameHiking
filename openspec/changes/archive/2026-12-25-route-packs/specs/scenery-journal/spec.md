## MODIFIED Requirements

### Requirement: 日誌依路線分組
登山日誌的風光 SHALL 依路線分組並列出所有已安裝的路線,既有的紀錄 MUST 保留。

#### Scenario: 兩條路線
- **WHEN** 打開登山日誌
- **THEN** 玉山主峰線與奇萊南華的風光分開列出,標題的總數為兩者合計

#### Scenario: 移除路線
- **WHEN** 移除一條看過風光的路線,之後再匯入
- **THEN** 看過的風光仍有紀錄
