## ADDED Requirements

### Requirement: 沒有路線時
沒有安裝任何路線時,遊戲 SHALL 仍能開啟,並提供匯入。

#### Scenario: 路線資料夾是空的
- **WHEN** 沒有任何路線時打開行前準備或探索地圖
- **THEN** 顯示「還沒有路線」與「匯入路線」,「出發」停用

#### Scenario: 選過的路線不見了
- **WHEN** 上次選的路線已經移除
- **THEN** 改選清單中的其他路線
