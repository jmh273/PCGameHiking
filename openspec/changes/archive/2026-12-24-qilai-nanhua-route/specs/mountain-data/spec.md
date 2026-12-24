# mountain-data Specification Delta

## ADDED Requirements

### Requirement: 奇萊南華路線
奇萊南華 SHALL 以雲天宮登山口為起點與有效出口、奇萊南峰為目標,並有南華山與光被八表兩條支線。已封閉的屯原舊線 MUST NOT 能走。

#### Scenario: 主線
- **WHEN** 載入奇萊南華
- **THEN** 主線依序經過能高越嶺岔路、雲海保線所、天池山莊與天池岔路,抵達奇萊南峰

#### Scenario: 接回原步道後的里程
- **WHEN** 查詢位於 10K 里程樁座標的步道位置
- **THEN** 顯示里程為 10.0K

#### Scenario: 已知高程
- **WHEN** 查詢奇萊南峰(3,358 m)與南華山(3,184 m)40 公尺內的最高地形
- **THEN** 與已知標高相差不超過 10 公尺

#### Scenario: 支線
- **WHEN** 沿支線由天池山莊走到光被八表
- **THEN** 里程由 0 遞增到 2.7,終點在碑前

### Requirement: 吊橋橋面
吊橋的橋面 SHALL 為兩端之間的直線,橋下的地形 MUST 低於橋面。

#### Scenario: 能高瀑布旁的吊橋
- **WHEN** 檢查橋中央
- **THEN** 橋下地形低於橋面
