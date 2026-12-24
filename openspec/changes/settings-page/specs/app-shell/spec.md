## ADDED Requirements

### Requirement: 設定頁
主選單 SHALL 提供「設定」,列出踏步裝置(關、手錶、手機)與畫質,目前的選項 MUST 看得出來。踏步裝置的狀態或可由玩家處理的原因 SHALL 顯示在同一列。

#### Scenario: 選擇手錶
- **WHEN** 玩家在設定頁把「踏步裝置」選為「手錶」
- **THEN** 開始連線,同一列顯示接下來要在手錶上做什麼;連上後顯示「已連線」

#### Scenario: 回主選單
- **WHEN** 玩家選擇「返回」或按下 Esc
- **THEN** 回到主選單,連線不中斷

## MODIFIED Requirements

### Requirement: 畫質切換
設定頁 SHALL 提供高、低兩級畫質並記住選擇。第一次啟動時,使用相容顯示方式的電腦 MUST 預設為低畫質。

#### Scenario: 切換後重新啟動
- **WHEN** 玩家改成低畫質,關閉遊戲後再開啟
- **THEN** 設定頁仍顯示低畫質
