## ADDED Requirements

### Requirement: 隨附的路線包
產物 SHALL 在 `routes` 資料夾附上隨附路線的路線包,執行檔 MUST NOT 內含路線。

#### Scenario: 解壓縮後直接玩
- **WHEN** 解壓縮後第一次啟動
- **THEN** 可以選擇所有隨附的路線

#### Scenario: 舊版更新
- **WHEN** 由執行檔內含路線的舊版以 `update.bat` 更新
- **THEN** `routes` 資料夾一併加入,暫存與日誌仍在

#### Scenario: 路線混入執行檔
- **WHEN** 匯出設定把路線資料包進執行檔
- **THEN** 建置後的檢查失敗並指出檔案
