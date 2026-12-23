# Proposal

## Why

現在每次更新都要自己開 Release 頁、下載、解壓縮再覆蓋。使用者要求盡快附上 `update.bat`,執行一次就完成更新。

## What Changes

- Windows 壓縮檔加入 `update.bat` 與 `update.ps1`。
- 執行後找出最新的正式 Release,下載、比對雜湊、換掉舊檔,再開啟遊戲。
- 任何一步失敗都保留原本可玩的版本,並說出原因。
- 發佈流程加入更新檢查,用本機的假 Release 實際跑一次更新。

**不做**:遊戲內更新提示、背景自動更新、只下載差異檔。

## Capabilities

### New Capabilities

無。

### Modified Capabilities

- `windows-release`: 產物多了更新程式,發佈前檢查多了更新檢查。

## Impact

- **新增**:`tools/player/update.bat`、`tools/player/update.ps1`、`tools/check_update.ps1`。
- **修改**:建置、冒煙檢查、發佈流程、玩家說明與 README。
- 專案為私人時,玩家的電腦要有 GitHub 登入;公開後不需要。
