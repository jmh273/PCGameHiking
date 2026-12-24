# Proposal

## Why

使用者試玩後要的是:涼亭能走進去休息、沿途風光自己出現並附寫實照片、玉山前峰這類岔路要走得上去、探索時能隨時換地方、自動與鍵盤用同一顆按鈕切換。支線本來就能走,但選項只在剛好停在岔路時出現,多走一步就消失,主選單背景圖的牌子還寫著「未開放」。

## What Changes

- 孟祿亭與白木林休憩亭可以走進去坐下休息,避開風雨並較快恢復體力。
- 沿途風光自動出現,附照片,走路不中斷;拿掉「觀察」按鈕。登山日誌也顯示照片。
- 岔路附近一直列出支線,選了就會自己走上去;支線以醒目的顏色標示。
- 探索模式途中可以打開地圖改選別的地點。
- 自動與鍵盤改為同一顆按鈕。
- 更新主選單背景圖。

不做:新增圓峰、南峰、東峰、八通關等目前未開放的路線;在涼亭過夜。

## Capabilities

### New Capabilities

- `pavilion-rest`:走進涼亭休息。

### Modified Capabilities

- `scenery-journal`:風光自動出現並附照片。
- `route-choice`:岔路附近持續提供支線選項。
- `exploration-mode`:途中改選地點。
- `trail-walk`:控制方式的切換按鈕。

## Impact

- 新增 `assets/sights/` 照片,全部登記來源與授權;執行檔變大。
- `rules/expedition.gd`、`hiker_state.gd`、`journey.gd`;`scripts/trail/`、日誌頁與地圖頁。
