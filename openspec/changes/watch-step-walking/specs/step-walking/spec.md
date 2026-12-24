# step-walking Specification Delta

## ADDED Requirements

### Requirement: 踏步前進
收到大於 0 的步頻時角色 SHALL 前進,步頻為 0 時 MUST 停下。步頻越高 SHALL 走得越快。鍵盤與按鈕 MUST 照常可用,且優先於踏步。

#### Scenario: 開始與停止
- **WHEN** 玩家原地踏步後停下
- **THEN** 角色前進,步頻歸零後停在原地,不會自動繼續走

#### Scenario: 走到岔路
- **WHEN** 踏步走到有開放支線的岔路
- **THEN** 角色停下等玩家選擇;選好後繼續踏步就走上選的路

#### Scenario: 停下選擇後的自動前進
- **WHEN** 選了方向後停止踏步
- **THEN** 角色停下

### Requirement: 連線狀態
連上與斷線時 SHALL 各提示一次。超過 3 秒沒有收到訊息 MUST 視為斷線並停止前進。沒有使用手錶時,遊戲 MUST 與原本相同。

#### Scenario: 途中斷線
- **WHEN** 踏步途中連線程式關閉
- **THEN** 角色在 3 秒內停下,並提示手錶斷線
