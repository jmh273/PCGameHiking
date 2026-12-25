# route-updates Specification

## Purpose

定義如何檢查、下載與發行路線的新版,讓玩家不更新遊戲也能取得新的路線內容。

## Requirements

### Requirement: 檢查路線更新
選路線的地方 SHALL 能檢查 git 上的路線清單,列出有新版的路線與還沒安裝的路線。遊戲 MUST 只在玩家按下時連網。

#### Scenario: 有新版
- **WHEN** 清單中某條路線的版本比安裝的新
- **THEN** 該路線旁出現「更新」

#### Scenario: 還沒安裝的路線
- **WHEN** 清單中有一條沒有安裝的路線
- **THEN** 列出它的名稱與「下載」

#### Scenario: 都是最新
- **WHEN** 清單中的路線都已安裝且不比安裝的新
- **THEN** 顯示已是最新

#### Scenario: 沒有網路
- **WHEN** 連不上網路時檢查更新
- **THEN** 說明無法連線,已安裝的路線照常可用

### Requirement: 直接更新
按下「更新」或「下載」SHALL 下載、驗證並安裝該路線,不需要重開遊戲,期間 MUST 顯示進度。任何失敗 MUST 說明原因並保留原本的路線。

#### Scenario: 更新完成
- **WHEN** 下載與檢查都通過
- **THEN** 路線換成新版,原本選取的路線不變

#### Scenario: 下載內容不符
- **WHEN** 下載的檔案大小或雜湊與清單不同,或下載中斷
- **THEN** 不安裝並說明下載沒有完成

#### Scenario: 需要較新的遊戲
- **WHEN** 新版路線的格式是這版遊戲不支援的
- **THEN** 說明需要先更新遊戲,不下載

#### Scenario: 暫存接不上
- **WHEN** 新版的路段不同,而這條路線有未完成的行程
- **THEN** 先確認才安裝,取消則保留原本的版本

#### Scenario: 換回隨附的版本
- **WHEN** 更新過隨附的路線後按「還原」並確認
- **THEN** 換回遊戲隨附的版本

### Requirement: 路線發行
推送 `route-<id>-v<版本>` 的 tag SHALL 檢查並打包該路線、建立 Release,最後更新路線清單。tag 的版本 MUST 等於該路線的 `pack.json`,且 MUST 比清單上的新。任何一步失敗 MUST NOT 更新清單。

#### Scenario: 成功發行
- **WHEN** 推送 `route-yushan-v2`,且玉山的版本是 2、檢查通過
- **THEN** Release 附上路線包,清單中的玉山指向它,大小與雜湊相符

#### Scenario: 版本不符
- **WHEN** tag 的版本和 `pack.json` 不同
- **THEN** 流程在建立 Release 之前失敗

#### Scenario: 流程重跑
- **WHEN** Release 已建立但清單沒有更新成功,重跑流程
- **THEN** 沿用已上傳的檔案更新清單
