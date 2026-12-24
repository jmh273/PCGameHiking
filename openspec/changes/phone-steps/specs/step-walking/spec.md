## ADDED Requirements

### Requirement: 手機計步
手機放在口袋、螢幕關著時,「行山計步」SHALL 持續計步並把步頻送給電腦上的遊戲。踏步停下後送出的步頻 MUST 歸零。手機不能使用時 SHALL 顯示原因。

#### Scenario: 放口袋踏步
- **WHEN** 玩家按「開始」、關掉螢幕放進口袋並原地踏步
- **THEN** 遊戲收到步頻

#### Scenario: 藍牙沒開
- **WHEN** 手機藍牙關著時按「開始」
- **THEN** 顯示「請先開啟手機的藍牙」

### Requirement: 手錶與手機二選一
連線程式 SHALL 只連玩家選的那一種裝置,兩者同時在附近時 MUST NOT 連錯。

#### Scenario: 兩者都在旁邊
- **WHEN** 玩家選手機,手錶也停在虛擬跑步畫面
- **THEN** 只連到手機
