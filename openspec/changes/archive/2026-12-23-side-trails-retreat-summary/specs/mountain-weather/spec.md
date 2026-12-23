## MODIFIED Requirements

### Requirement: 海拔影響
海拔越高,氣溫 SHALL 越低;海拔高於主南岔路的裸露稜線,風 MUST 比林線以下強,支線也適用。

#### Scenario: 山頂與登山口
- **WHEN** 比較同一時刻的主峰與登山口
- **THEN** 主峰氣溫較低、風較強

#### Scenario: 北峰支線
- **WHEN** 強風時走在北峰支線
- **THEN** 風速與主線相同海拔處相同
