# camera-views Specification

## Purpose

讓玩家以不同角度看步道與山景。

## Requirements

### Requirement: 三種視角
玩家 SHALL 能隨時在 POV、跟隨與空拍機三種視角間切換,切換 MUST NOT 影響位置、步調或規則。每種視角都能拖曳滑鼠環顧,鏡頭 MUST NOT 穿入地面。

#### Scenario: POV
- **WHEN** 玩家切換到 POV
- **THEN** 鏡頭位於角色眼睛高度,看不到自己的身體

#### Scenario: 空拍機視角
- **WHEN** 玩家切換到空拍機視角並前進
- **THEN** 鏡頭在角色後上方高處跟著移動,畫面中看得到角色

#### Scenario: 下次沿用
- **WHEN** 玩家選擇 POV 後離開,再開始另一次行程
- **THEN** 仍是 POV

### Requirement: 下坡時的鏡頭
走下坡時,跟隨視角 SHALL 隨坡度抬高,POV SHALL 往下看,讓玩家看得到角色與前方的路。

#### Scenario: 碎石坡
- **WHEN** 角色由主北岔路往北峰下坡
- **THEN** 跟隨視角中角色沒有被地形擋住
