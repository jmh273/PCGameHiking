# scenery-journal Specification Delta

## ADDED Requirements

### Requirement: 健身紀錄
登山日誌 SHALL 有「健身」分頁,由新到舊列出每次的日期、路線與運動數據;沒有量到的數據 MUST 留空。

#### Scenario: 查看紀錄
- **WHEN** 健身兩次後打開日誌的「健身」
- **THEN** 列出兩筆,最近的在前
