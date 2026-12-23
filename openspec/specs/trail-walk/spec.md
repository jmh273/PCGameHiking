# trail-walk Specification

## Purpose

定義玩家沿步道前進的方式:步調、停下、掉頭、環顧,以及遊戲時間如何隨行走推進,且規則可脫離畫面單獨執行。

## Requirements

### Requirement: 沿步道自動前進
角色 SHALL 沿目前路線自動前進,玩家 MUST NOT 能離開步道。

#### Scenario: 出發
- **WHEN** 玩家在主選單選擇「開始」
- **THEN** 角色位於塔塔加登山口,面向主峰方向,處於停下狀態

#### Scenario: 抵達端點
- **WHEN** 角色走到玉山主峰,或回到塔塔加登山口
- **THEN** 角色停在該處,不超出路線

### Requirement: 步調
玩家 SHALL 能選擇停下、慢、正常與快。正常步調的時間等於路段資料;慢 MUST 較久,快 MUST 較短。

#### Scenario: 正常步調走完全程
- **WHEN** 以正常步調從登山口走到主峰
- **THEN** 遊戲時間經過 410 分鐘

#### Scenario: 停下
- **WHEN** 玩家選擇停下
- **THEN** 位置不變,遊戲時間繼續前進

### Requirement: 掉頭
玩家 SHALL 能在路線上任何位置掉頭,並改用另一個方向的行走時間。

#### Scenario: 途中掉頭
- **WHEN** 玩家在 5K 掉頭並繼續前進
- **THEN** 角色朝登山口前進,里程逐漸減少

### Requirement: 環顧
玩家 SHALL 能在前進或停下時轉動鏡頭,且鏡頭 MUST NOT 穿入地面。

#### Scenario: 停下環顧
- **WHEN** 玩家停下並拖曳滑鼠
- **THEN** 鏡頭繞角色轉動,角色位置與方向不變

### Requirement: 規則不依賴畫面
路線與行程規則 SHALL 能在沒有 3D 畫面時執行,結果 MUST NOT 受畫面更新頻率影響。

#### Scenario: 不同更新頻率
- **WHEN** 以每次 0.1 分鐘與每次 5 分鐘兩種步進,模擬同一段行程
- **THEN** 抵達主峰的遊戲時間相同

### Requirement: 暫停與返回
玩家 SHALL 能以 Esc 暫停,並選擇繼續或回到主選單。因為沒有存檔,回主選單前 MUST 先確認。

#### Scenario: 暫停
- **WHEN** 玩家按下 Esc
- **THEN** 遊戲時間與角色停止,顯示「繼續」與「回主選單」

#### Scenario: 確認離開
- **WHEN** 玩家選擇「回主選單」
- **THEN** 顯示這次行程不會保留的確認,同意後才回到主選單
