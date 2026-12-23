# windows-release Delta

## ADDED Requirements

### Requirement: 一鍵更新
產物 SHALL 附上 `update.bat`。執行後 MUST 把同一資料夾的遊戲更新到版號最大的正式 Release,並在換檔前比對雜湊。失敗時 MUST 保留原本的版本並說明原因,且 MUST NOT 刪除資料夾內的其他檔案。

#### Scenario: 有新版
- **WHEN** 已安裝舊版,執行 `update.bat`
- **THEN** 遊戲與更新程式都換成新版,玩家自己的檔案仍在,並開啟遊戲

#### Scenario: 已是最新版
- **WHEN** 已安裝最新版,執行 `update.bat`
- **THEN** 不下載,直接開啟遊戲

#### Scenario: 下載內容損壞
- **WHEN** 下載檔案的雜湊與 Release 記錄不同
- **THEN** 更新失敗並說明原因,原本的版本不變

#### Scenario: 遊戲正在執行
- **WHEN** 遊戲開著時執行 `update.bat`
- **THEN** 請玩家先關閉遊戲,不強制結束,也不換檔

### Requirement: 發佈前檢查更新程式
發佈流程 SHALL 用打包好的壓縮檔實際執行一次更新,失敗時 MUST NOT 建立 Release。

#### Scenario: 壓縮檔缺少更新程式
- **WHEN** 壓縮檔內沒有 `update.bat`
- **THEN** 流程失敗並指出缺少的檔案
