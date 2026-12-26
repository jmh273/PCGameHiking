# mountain-weather Specification

## Purpose

定義山上的天氣如何隨時間與海拔變化、如何影響畫面與行走,以及行前與山莊預報的可信程度,讓玩家在資訊不完全時做判斷。

## Requirements

### Requirement: 天氣種類與變化
天氣 SHALL 為晴、霧、雨、強風之一,並隨時間變化。相同的亂數種子 MUST 產生相同的天氣。

#### Scenario: 重現天氣
- **WHEN** 以相同種子產生兩次天氣
- **THEN** 兩天內每個小時的天氣、氣溫與風速都相同

#### Scenario: 午後變天
- **WHEN** 統計 500 個種子的天氣
- **THEN** 下午出現霧或雨的比例高於上午

### Requirement: 海拔影響
海拔越高,氣溫 SHALL 越低;海拔高於主南岔路的裸露稜線,風 MUST 比林線以下強,支線也適用。

#### Scenario: 山頂與登山口
- **WHEN** 比較同一時刻的主峰與登山口
- **THEN** 主峰氣溫較低、風較強

#### Scenario: 北峰支線
- **WHEN** 強風時走在北峰支線
- **THEN** 風速與主線相同海拔處相同

### Requirement: 預報有誤差
預報 SHALL 列出兩天的上午與下午天氣。預報 MUST 可能與實際不同,且越遠越不準。

#### Scenario: 準確度
- **WHEN** 統計 500 個種子的預報
- **THEN** 第一天的準確率介於 70% 到 90%,且高於第二天

### Requirement: 天氣影響行走
雨與強風 SHALL 使行走變慢;入夜後沒有頭燈時 MUST 更慢。霧只縮短視距,不影響標示。

#### Scenario: 強風
- **WHEN** 強風時走在主峰附近
- **THEN** 相同距離花費的時間比晴天長

#### Scenario: 起霧
- **WHEN** 天氣為霧
- **THEN** 遠處山形看不見,但路線條、場景名稱與指標牌仍清楚

### Requirement: 天氣顯示
遊戲 SHALL 一直顯示目前天氣,並以畫面呈現霧、雨、強風與天色。

#### Scenario: 開始下雨
- **WHEN** 天氣由晴轉雨
- **THEN** 天氣文字變為「雨」,畫面出現雨絲

### Requirement: 健身模式的天氣
健身模式中雨與強風 SHALL 使行走變慢,但 MUST NOT 超過晴天所需時間的 1.15 倍;霧與夜晚 MUST NOT 減速。

#### Scenario: 稜線強風
- **WHEN** 健身模式在強風時走在主峰附近
- **THEN** 相同距離花費的時間比晴天長,且不超過 1.15 倍
