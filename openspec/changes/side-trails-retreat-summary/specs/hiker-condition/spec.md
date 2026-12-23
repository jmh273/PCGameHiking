## MODIFIED Requirements

### Requirement: 待援
體溫低於 33°C 或高山症達到 100 時,行程 SHALL 結束並顯示結算,包含「待援」、原因、時間與位置。

#### Scenario: 失溫
- **WHEN** 體溫降到 33°C 以下
- **THEN** 結算顯示「待援」與「失溫」,只能回主選單
