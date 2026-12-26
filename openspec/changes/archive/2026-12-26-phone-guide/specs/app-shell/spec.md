## ADDED Requirements

### Requirement: 手機 App 的下載說明
設定頁的踏步裝置選「手機」且還沒連上時,SHALL 顯示 QR 碼,手機掃描後開啟下載與連線說明;連上後或選其他裝置時 MUST NOT 顯示。

#### Scenario: 還沒安裝 App
- **WHEN** 玩家選「手機」,而手機還沒連上
- **THEN** 顯示 QR 碼與需要的 Android 版本

#### Scenario: 連上後
- **WHEN** 手機連線成功
- **THEN** QR 碼收起,只顯示「已連線」
