## MODIFIED Requirements

### Requirement: 留白區的地形
官方資料沒有提供高程的範圍 SHALL 以開放的表面高程取得山坡的形狀,並扣掉它與官方地形、已知路面高程的差;核對文件 MUST 標明 MUST NOT 當成實測。

#### Scenario: 觀霧起點
- **WHEN** 由觀霧沿林道走過留白區
- **THEN** 地形連續,任一段 200 公尺的坡度不超過 16%

#### Scenario: 林道兩側
- **WHEN** 由觀霧沿林道走過留白區
- **THEN** 一側是上坡、另一側是下坡,不是平地
