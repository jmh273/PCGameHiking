# trail-walk Specification Delta

## MODIFIED Requirements

### Requirement: 自然的步行速度
角色 SHALL 以自然的步行速度前進:畫面上每走 1 公尺,里程前進 10 公尺;整段走完的路段則為 1 公尺。里程與遊戲時間 MUST 依路段資料計算,不受畫面換算影響。

#### Scenario: 正常步調
- **WHEN** 以正常步調走任何一段路,不論上山或下山
- **THEN** 角色在畫面上每秒移動不超過 2 公尺

#### Scenario: 腳步配合移動
- **WHEN** 角色前進
- **THEN** 擺動的步數與畫面上走過的距離相符

## ADDED Requirements

### Requirement: 整段走完的路段
地形或景物有明顯變化的路段 SHALL 整段走完,MUST NOT 略過,包含所有橋、岩壁、鐵鍊與鋼棚,以及路面種類改變處。

#### Scenario: 大峭壁
- **WHEN** 角色走過大峭壁
- **THEN** 從岩壁的一端連續走到另一端

#### Scenario: 往北峰
- **WHEN** 角色由主北岔路走到八通關岔路
- **THEN** 畫面一路連續下降超過 130 公尺,途中不變暗
