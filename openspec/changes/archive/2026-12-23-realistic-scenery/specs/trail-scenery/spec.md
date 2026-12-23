# trail-scenery Specification

## Purpose

定義步道沿線的地表、植被、天空與登山者如何呈現,讓畫面接近台灣高山的真實樣貌,同時不遮住路與標示,也不影響登山規則的計算結果。

## ADDED Requirements

### Requirement: 地表隨環境變化
地表 SHALL 依高度與坡度呈現草坡、林地、岩壁與碎石,並具有材質細節;路面 MUST 與兩側地面可區分。

#### Scenario: 從登山口走到主峰
- **WHEN** 角色由塔塔加登山口走到玉山主峰
- **THEN** 沿途由森林與草坡逐漸變為碎石與岩壁,路面一路都看得出來

### Requirement: 沿線植被
步道沿線 SHALL 依高度長出樹木、草、灌木與石頭。植被 MUST NOT 長在路面上,樹木 MUST NOT 長在標示 9 公尺內。

#### Scenario: 林道
- **WHEN** 角色在 2.7K 前峰登山口
- **THEN** 兩側有樹林,路面沒有植物,指標牌沒有被樹擋住

#### Scenario: 主峰附近
- **WHEN** 角色接近玉山主峰
- **THEN** 周圍沒有樹木,只有石頭與零星植物

### Requirement: 天空與光線
天空 SHALL 依時刻與天氣改變,陽光方向隨時刻移動並產生影子;入夜後 MUST 能靠頭燈看見前方路面。

#### Scenario: 日出
- **WHEN** 遊戲時間為 06:00 且天氣為晴
- **THEN** 太陽接近地平線,光線偏暖,影子很長

#### Scenario: 夜間有頭燈
- **WHEN** 遊戲時間為 04:00 且攜帶頭燈
- **THEN** 前方路面被照亮,其餘很暗

### Requirement: 登山者外觀反映裝備
登山者 SHALL 隨步伐擺動四肢。穿上雨衣時 MUST 改變外觀,帶登山杖時 MUST 拿在手上。

#### Scenario: 穿上雨衣
- **WHEN** 玩家穿上雨衣
- **THEN** 角色的上衣變成雨衣的顏色

### Requirement: 畫面不影響規則
畫質與植被 MUST NOT 改變行走時間、狀態或天氣。

#### Scenario: 改變畫質
- **WHEN** 以相同種子與操作,分別用高畫質與低畫質進行
- **THEN** 行程結果相同
