# app-shell Delta

## ADDED Requirements

### Requirement: 畫質切換
主選單 SHALL 提供高、低兩級畫質並記住選擇。第一次啟動時,使用相容顯示方式的電腦 MUST 預設為低畫質。

#### Scenario: 切換後重新啟動
- **WHEN** 玩家改成低畫質,關閉遊戲後再開啟
- **THEN** 主選單仍顯示低畫質

## MODIFIED Requirements

### Requirement: 沒有獨立顯示卡也能開啟
在不支援 Vulkan 與 Direct3D 12 的電腦上,遊戲 SHALL 自動改用相容的顯示方式並正常顯示主選單與步道,不需要使用者設定。

#### Scenario: 在沒有 GPU 的虛擬機開啟
- **WHEN** 在只支援 OpenGL 的電腦上啟動遊戲
- **THEN** 主選單正常顯示,並自動使用低畫質
