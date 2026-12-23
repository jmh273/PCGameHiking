## ADDED Requirements

### Requirement: 路況與建物資料
每條線的每個里程 SHALL 對應一種路面;位置未經查證的設施 MUST 標記為約略。建物所在的平台高程 MUST 平整。

#### Scenario: 路面資料完整
- **WHEN** 檢查每條線的每個 0.1K
- **THEN** 都有一種路面

#### Scenario: 建物平台
- **WHEN** 檢查孟祿亭的平台範圍
- **THEN** 高低差不超過 0.6 公尺
