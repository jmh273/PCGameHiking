# Spec Delta

## ADDED Requirements

### Requirement: 途中按鈕的位置
途中的操作按鈕 SHALL 直排在畫面右側,同類的放在同一格;底部只有路線條。按鈕 MUST NOT 與岔路清單、路線條重疊,不能用時停用而不隱藏。

#### Scenario: 岔路清單出現
- **WHEN** 在 1280×720 的畫面走到岔路
- **THEN** 岔路清單顯示在按鈕左邊,兩者都完整可見
