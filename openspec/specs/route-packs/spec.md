# route-packs Specification

## Purpose

定義路線包的內容、匯入前的檢查、移除,以及換版後暫存的處理,讓路線能與主程式分開增減。

## Requirements

### Requirement: 路線包只含資料
每條路線 SHALL 是一個獨立的 zip,內含路線、地形、風光、照片與素材來源。路線包 MUST NOT 能執行程式或改變主程式的檔案。

#### Scenario: 夾帶其他檔案
- **WHEN** 路線包另外含有程式檔
- **THEN** 遊戲不讀取也不執行該檔

### Requirement: 匯入路線
行前準備與探索地圖 SHALL 能選擇或拖入路線包來匯入。匯入後 MUST 立即可選,不需要重開遊戲。更新遊戲 MUST NOT 影響匯入的路線。

#### Scenario: 匯入新路線
- **WHEN** 玩家匯入一條沒有安裝過的路線
- **THEN** 該路線出現在清單並被選取,可以直接出發

#### Scenario: 已有同一條路線
- **WHEN** 匯入的路線與先前匯入的路線 id 相同
- **THEN** 先確認並列出兩者的版本,同意才取代

#### Scenario: 遊戲已附相同或較新的版本
- **WHEN** 匯入的版本沒有比隨附的新
- **THEN** 不匯入並說明原因

### Requirement: 匯入前檢查
路線包 SHALL 在安裝前檢查完整性與內容。檢查失敗時 MUST 說明原因,且 MUST NOT 影響已安裝的路線。

#### Scenario: 不是路線包
- **WHEN** 選擇的檔案不是 zip,或 zip 內沒有 `pack.json`
- **THEN** 說明它不是路線檔

#### Scenario: 檔案損壞
- **WHEN** 任一檔案缺少或與記錄的雜湊不符
- **THEN** 說明檔案不完整

#### Scenario: 需要較新的遊戲
- **WHEN** 路線包的格式版本或設施種類是這版遊戲不認得的
- **THEN** 說明需要更新遊戲

#### Scenario: 路線走不通
- **WHEN** 起點到目標之間沒有相連的路段
- **THEN** 不匯入並指出問題

### Requirement: 移除匯入的路線
匯入的路線 SHALL 能移除,移除前 MUST 先確認。行程暫存與日誌紀錄 MUST 保留。隨附的路線不提供移除。

#### Scenario: 移除後重新匯入
- **WHEN** 移除一條有暫存的路線,之後再匯入同一個檔案
- **THEN** 原本的暫存仍可繼續

### Requirement: 路線換版後的暫存
路段結構改變後,舊的行程暫存 MUST NOT 用來接續。

#### Scenario: 新版增加路段
- **WHEN** 有暫存的路線換成路段不同的版本
- **THEN** 行前準備不顯示「繼續」,可以重新出發
