# mountain-weather Specification Delta

## ADDED Requirements

### Requirement: 健身模式的天氣
健身模式中雨與強風 SHALL 使行走變慢,但 MUST NOT 超過晴天所需時間的 1.15 倍;霧與夜晚 MUST NOT 減速。

#### Scenario: 稜線強風
- **WHEN** 健身模式在強風時走在主峰附近
- **THEN** 相同距離花費的時間比晴天長,且不超過 1.15 倍
