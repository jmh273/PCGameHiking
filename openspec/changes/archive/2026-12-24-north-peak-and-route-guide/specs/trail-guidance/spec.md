# trail-guidance Specification Delta

## ADDED Requirements

### Requirement: 前方路線
玩家 SHALL 能開關前方路線,在場景中標出從目前位置到目的地要走的路;被地形擋住的部分 MUST 仍可辨認。選擇 MUST 在下次行程沿用,標示 MUST NOT 出現在拍下的照片中。

#### Scenario: 開啟
- **WHEN** 玩家在主線上往主峰走時開啟路線
- **THEN** 前方的步道標出路線,身後沒有

#### Scenario: 撤退
- **WHEN** 開啟路線後在支線上選擇撤退
- **THEN** 標出的路線改為回到登山口的方向
