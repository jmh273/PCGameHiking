# route-selection Specification Delta

## ADDED Requirements

### Requirement: 選擇路線
行前準備與探索地圖 SHALL 列出所有路線讓玩家選擇,選中的 MUST 看得出來,並在下次開啟時沿用。

#### Scenario: 登山模式選奇萊南華
- **WHEN** 玩家在行前準備選擇「奇萊南華」後出發
- **THEN** 角色位於雲天宮登山口,目的地為奇萊南峰

#### Scenario: 探索地圖換路線
- **WHEN** 玩家在探索地圖選擇「奇萊南華」
- **THEN** 地圖換成奇萊南華的地形與軌跡,原本在玉山選的位置不沿用

#### Scenario: 記住選擇
- **WHEN** 選擇奇萊南華後關閉遊戲再開啟
- **THEN** 行前準備仍選著奇萊南華

#### Scenario: 途中打開地圖
- **WHEN** 探索模式途中打開地圖
- **THEN** 路線按鈕停用,只能選目前這條路線上的地點
