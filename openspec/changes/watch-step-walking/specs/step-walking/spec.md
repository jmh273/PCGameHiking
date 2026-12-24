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
- **THEN** 角色在 3 秒內停下,並提示手錶連線程式已關閉

### Requirement: 斷線後重新連線
手錶斷線時連線程式 SHALL 持續重試,畫面 MUST 一直顯示重新連線中與重試次數,直到連上。重試 5 次仍未連上時 SHALL 提示玩家在手錶上重新進入虛擬跑步。已走的距離 MUST 保留。

#### Scenario: 走遠再回來
- **WHEN** 踏步途中手錶離開藍牙範圍,之後回來
- **THEN** 離開時角色停下並顯示「手錶斷線,重新連線中」;連上後該文字消失,踏步可繼續前進

### Requirement: 短暫漏報不停下
穩定踏步中步頻短暫變低或漏報 1 秒時,角色 SHALL 只放慢,MUST NOT 停下。

#### Scenario: 漏報一筆
- **WHEN** 步頻 126 時漏報 1 秒,再回到 140
- **THEN** 角色一直在走

### Requirement: 運動數據
連上手錶後,畫面 SHALL 顯示與手錶相同的心率、步頻、配速與這一趟估計走的距離,並 MUST 與步道的時間、海拔、里程與天氣分開顯示。沒有用過手錶時 MUST NOT 顯示。

#### Scenario: 踏步中
- **WHEN** 以步頻 120 踏 2,000 步
- **THEN** 顯示步頻 120、配速 11'54" 與 1.40 km
