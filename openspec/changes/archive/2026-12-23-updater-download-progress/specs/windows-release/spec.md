## MODIFIED Requirements

### Requirement: 一鍵更新
產物 SHALL 附上 `update.bat`。執行後 MUST 把同一資料夾的遊戲更新到版號最大的正式 Release,並在換檔前比對雜湊。下載期間 MUST 定時顯示進度。失敗時 MUST 保留原本的版本並說明原因,且 MUST NOT 刪除資料夾內的其他檔案。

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

#### Scenario: 下載需要一段時間
- **WHEN** 下載超過數秒
- **THEN** 每隔幾秒顯示一行已下載量、百分比、速度與剩餘時間

#### Scenario: 下載中斷
- **WHEN** 下載到一半連線中斷,或超過 60 秒沒有收到資料
- **THEN** 更新失敗並說明下載沒有完成,原本的版本不變
