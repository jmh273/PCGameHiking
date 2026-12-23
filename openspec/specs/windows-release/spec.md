# windows-release Specification

## Purpose

定義《行山》Windows 版的產物內容、發佈前必須通過的檢查,以及哪些觸發方式可以真正發佈,讓每個版本都能直接執行且來源可驗證。

## Requirements

### Requirement: 免安裝的 Windows 產物
每個版本 SHALL 產出一個 `PCGameHiking-v<版號>-windows-x64.zip`,內含執行檔、說明檔與授權文件。解壓縮後 MUST 可直接執行,不需要安裝其他軟體,也不需要網路。

#### Scenario: 在專案以外的位置執行
- **WHEN** 把 zip 解壓縮到專案以外的資料夾,並從另一個工作目錄啟動執行檔
- **THEN** 主選單正常載入,回報的版號等於 zip 檔名中的版號

#### Scenario: 授權文件
- **WHEN** 查看 zip 的內容
- **THEN** 其中包含 Godot Engine 與 Noto Sans TC 的授權文件

### Requirement: 產物不含開發內容
Windows 產物 MUST NOT 包含測試、測試框架、開發腳本、規劃文件或任何金鑰。

#### Scenario: 測試框架混入產物
- **WHEN** 匯出設定沒有排除測試框架
- **THEN** 建置後的檢查失敗,並指出混入的路徑

### Requirement: 發佈前檢查
發佈流程 SHALL 依序通過單元測試、建置與打包版檢查,任何一項失敗 MUST 停止且不建立 Release。

#### Scenario: 沒有執行任何測試
- **WHEN** 測試程序結束,但沒有回報任何通過的測試
- **THEN** 流程失敗

#### Scenario: 打包版無法載入主選單
- **WHEN** 打包後的執行檔啟動後沒有回報主選單載入完成
- **THEN** 流程失敗,且不建立 Release

#### Scenario: 打包版版號不符
- **WHEN** 打包後的執行檔回報的版號與預期不同
- **THEN** 流程失敗,並列出兩個版號

### Requirement: 以 tag 發佈
推送格式為 `v<主>.<次>.<修>` 的 tag SHALL 觸發發佈;tag 版號 MUST 等於專案版號。成功時建立同名的 GitHub Release,附檔只有該版本的 zip。

#### Scenario: 成功發佈
- **WHEN** 專案版號為 `0.1.0`,推送 tag `v0.1.0`,且所有檢查通過
- **THEN** 建立 Release `v0.1.0`,附檔只有 `PCGameHiking-v0.1.0-windows-x64.zip`

#### Scenario: tag 與專案版號不同
- **WHEN** 專案版號為 `0.1.0`,推送 tag `v0.2.0`
- **THEN** 流程在建置前失敗,列出兩個版號,且不建立 Release

### Requirement: 手動觸發只能試跑
手動觸發 SHALL 只用於試跑:執行相同的測試、建置與檢查,並保留產物供下載,但 MUST NOT 建立 Release。

#### Scenario: 試跑
- **WHEN** 以試跑模式手動觸發
- **THEN** 完成所有檢查並提供 zip 下載,沒有新的 Release

#### Scenario: 手動要求正式發佈
- **WHEN** 手動觸發時關閉試跑模式
- **THEN** 流程在第一步失敗,並說明只能以 tag 發佈

### Requirement: 建置工具來源可驗證
下載的 Godot 編輯器與匯出範本 SHALL 與專案中記錄的雜湊值比對,不符時 MUST 停止,且不使用該檔案。

#### Scenario: 雜湊不符
- **WHEN** 下載的檔案與記錄的雜湊不同
- **THEN** 安裝步驟失敗並指出檔名,不解壓縮該檔案
