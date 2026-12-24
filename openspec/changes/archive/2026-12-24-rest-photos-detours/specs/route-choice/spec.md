# Spec Delta

## ADDED Requirements

### Requirement: 岔路附近可選支線
在有開放支線的岔路附近,即使沒有停在岔路上,也 SHALL 列出可以走的支線;選擇後角色 MUST 自行走到岔路並轉入支線。

#### Scenario: 走過頭
- **WHEN** 角色走過前峰登山口 100 公尺後選擇玉山前峰
- **THEN** 角色走回岔路,轉入支線並登上玉山前峰,途中不停下

#### Scenario: 鍵盤控制
- **WHEN** 鍵盤控制下選擇玉山前峰後按住前進
- **THEN** 角色走上支線並抵達玉山前峰
