# 行山

3D 台灣登山遊戲,可以挑戰登山決策,也可以原地踏步運動(Godot 4.7.2,Windows)。隨附八條路線,也可以匯入其他路線:

- **玉山主峰線**:從塔塔加走到主峰並下山,有前峰、西峰(含山神祠)與北峰支線。
- **奇萊南華**:屯原舊線已崩塌封閉,由雲天宮登山口進入,經天池山莊到奇萊南峰,有南華山與光被八表支線。
- **奇萊主北**:由滑雪山莊旁的登山口經小奇萊、黑水塘、成功山屋上稜線,到奇萊主峰與北峰。北峰最後一段與崩溝要拉著繩子攀爬。
- **大霸群峰**:由觀霧走大鹿林道東線到馬達拉溪登山口,經九九山莊到大霸尖山霸基,有加利山、伊澤山與小霸尖山支線,共四座百岳。大霸霸頂禁止攀登,遊戲中也上不去。
- **合歡群峰**:沿台 14 甲串起合歡山主峰、東峰、石門山與南峰。
- **合歡北西峰**:由台 14 甲旁的登山口上合歡北峰,經反射板與連續起伏的稜線到合歡西峰。
- **嘉明湖**:由向陽森林遊樂區經向陽山屋、向陽大崩壁與避難山屋到嘉明湖,順登向陽山與三叉山。
- **南橫三星**:沿台 20 線串起庫哈諾辛山、塔關山與關山嶺山。

途中要顧體力、體溫、水分、熱量與高山症,也會遇到天氣變化;沿途的風光會附照片自動出現並收進登山日誌。

**想直接玩**:請看[安裝與設定](docs/INSTALL.md)。以下的環境與指令是給開發用的。

規劃在 `openspec/`。不可作為實際登山導航。

## 環境

- Windows 10/11,PowerShell 5.1 以上。
- Godot 4.7.2 與 Windows 匯出範本:由下面的安裝腳本下載並比對雜湊,安裝到 `C:\tools\godot\4.7.2` 與 `%APPDATA%\Godot\export_templates`。範本整包約 1.28 GB,只保留需要的檔案。
- [uv](https://docs.astral.sh/uv/):打包手錶連線程式與重新產生山區資料時使用。
- Godot 裝在別處時,把環境變數 `GODOT` 設為 `*_console.exe` 的路徑。

腳本被執行原則擋下時,先在同一個視窗執行 `Set-ExecutionPolicy -Scope Process Bypass`。

## 指令(PowerShell,專案根目錄)

```powershell
tools\setup_godot.ps1      # 安裝 Godot(只需一次)
tools\test.ps1             # 單元測試
tools\build_windows.ps1    # 產出 build\PCGameHiking-v<版號>-windows-x64.zip
tools\smoke_windows.ps1    # 檢查打包後的執行檔
tools\check_update.ps1     # 用本機的假 Release 檢查 update.bat
```

`tools\smoke_windows.ps1 -Shots <資料夾>` 會改以視窗模式執行並存下截圖。

調整 `rules/` 或 `data/gear.json` 的數值後,用批次模擬看各種走法的勝敗(約 25 秒):

```powershell
& C:\tools\godot\4.7.2\Godot_v4.7.2-stable_win64_console.exe --headless --path . -s res://tools/simulate.gd
& C:\tools\godot\4.7.2\Godot_v4.7.2-stable_win64_console.exe --headless --path . -s res://tools/simulate.gd -- 25 qilai   # 奇萊南華,每種走法 25 局;其他路線改成 data/ 底下的資料夾名稱
```

## 操作

- 路線在行前準備或健身地圖上選,會記住上次的選擇。按「匯入路線」選路線檔(zip),或把檔案拖進視窗,就能加入新路線;匯入的路線可以移除,暫存與日誌會保留。按「檢查更新」會連上 GitHub,列出可以更新或下載的路線。
- 主選單的「登山模式」從登山口出發,要顧裝備、狀態與天氣;「健身模式」用來踏步運動、看風景,在地圖上點軌跡的任何一點出發,不消耗狀態,不會待援或被迫停下;途中點下方的路線條,或按「地圖」(G)改到別的地點。離開後各路線會記住位置。
- 健身模式出發前可以選天氣「多變」或「晴天」;風雨只會稍微變慢。岔路沿原路線繼續走,走到盡頭自動折返。按「結束運動」會顯示運動時間、步數、步頻、心率與爬升,並存進登山日誌的「健身」(移動不到 1 分鐘不記)。
- 主選單的「路線導覽」選好路線後自動播放,3 分鐘以內看完最重要的場景,用到 POV、跟隨、空拍機三種視角,最後放空拍機環繞。空白鍵暫停(可拖曳環顧),左右鍵換景,Esc 結束。不影響日誌、暫存與健身紀錄。各路線的編排在 `data/tours.json`,沒有編排的匯入路線會自動挑選。
- 途中下方的路線條可以按「高度」(H)換成高度圖,看得到主線與所有支線的起伏、地標、岔路與目前位置。健身模式點圖上任何一處(包含支線)就到那裡。
- 登山模式走到一半可以按「儲存離開」回主選單,關閉遊戲時也會自動存檔,每條路線各一份;在行前準備選該路線,按「繼續」接著走。
- 右側按鈕有掉頭、撤退、視角、看風景、穿脫外套與雨衣。
- W/S 或上下鍵前進後退,A/D 或左右鍵轉身,放開就停下。有節奏地點前進鍵時,每一下算一步,點得越快走得越快(步頻顯示在左上角),接著按住就維持那個步頻。按住前進滿 5 秒後會自動前進,放開也繼續走,再按任一方向鍵就接手。
- 「路線」(L)在場景中標出接下來要走的路,被山擋住的部分以淡色顯示。
- 視角有 POV、跟隨與空拍機(C 切換),拖曳滑鼠環顧。
- 在山頂按「起飛」(F)放出空拍機,繞山頂一圈後自己飛回來;霧、雨、強風與天黑不能飛。
- 岔路前後 150 公尺內可以按「登上玉山前峰」等按鈕走支線;登山模式走到岔路會停下,在右側選方向就會自動走過去,放開再按前進則照原方向走。在主線岔路繼續按著前進,8 秒沒有選擇就沿主線走。
- 左上角的「元氣」會因爬坡、強風和下雨降低;坐下休息、吃東西、登頂、看到風光和過夜會提升。登山模式元氣太低會走得慢,用完後 90 分鐘內沒有休息就要待援;健身模式只供參考。
- 在山屋、涼亭、景點與山頂附近可以「坐下休息」(E),角色會走到座位坐下,還能吃一次東西。山屋和涼亭沒有風雨,露天的長椅仍會淋雨;登山模式坐著時時間過得較快。再按一次或按前進就走回步道。
- 「撤退」列出能下山的出口與時間,選定後一路走回去。
- 回到登山口或待援時行程結束,顯示分數與時間軸。
- 按住或按下 Tab 看五項狀態;某一項危險時會自己出現。
- 下午 2 點後在排雲山莊、天池山莊或九九山莊可以過夜,選 02:30 起床能趕上日出。
- 走近風光時會自動出現照片與說明,十幾秒後收起。有些只在特定時段或天氣出現。
- 「辨山」(V)標出看得到的山頭,「拍照」(P)存下不含介面的畫面。
- 看過的風光、行程與照片在主選單的「登山日誌」,檔案在 `%APPDATA%\PCGameHiking`。

## 用手錶踏步前進(試驗中)

原地踏步讓角色前進。需要能送出「虛擬跑步」資料的 Garmin 手錶,以及電腦的藍牙。

1. 在主選單的「設定」把「踏步裝置」選為「手錶」。
2. 手錶選「虛擬跑步」,停在等待配對的畫面,靠近電腦,等設定頁顯示「已連線」;主選單的「設定」旁也看得到。
3. 進入步道後開始踏步。步頻沒有反應時,按一次手錶的 START。

右上角顯示手錶的心率、步頻,以及由步數估計的配速與距離(一步 0.7 公尺);左上角是步道上的時間、海拔、里程與天氣。步頻 120 為平常速度,越快走得越快。踏步時按住 A 或 D 可以轉身往回走,在岔路轉身則走上面向的路。

走遠或斷線後會自動重連,右上角顯示「手錶斷線,重新連線中」與次數;一直連不上時,關閉手機藍牙,並在手錶上退出「虛擬跑步」再重新進入。在設定關掉或離開遊戲就會斷開。

岔路仍用鍵盤或滑鼠選。開發時從設定開啟需要 uv;沒有手錶時執行 `uv run tools\watch_link.py --fake`,會以步頻 120 重複踏步 20 秒、停 8 秒。

## 用手機踏步前進(試驗中)

沒有手錶時,用放在口袋的 Android 手機(10 以上)計步。

1. 照[手機的下載與連線說明](docs/PHONE.md)安裝「行山計步」,開啟後按「開始」並允許權限。
2. 遊戲的「設定」把「踏步裝置」選為「手機」,等兩邊都顯示「已連線」。
3. 手機放進口袋,進入步道後開始踏步。

手機沒有心率,其餘和手錶相同。App 在 `mobile/android/`;開發時執行 `uv run tools\watch_link.py --phone` 可以只看收到的步頻。

```bash
cd mobile/android && ./gradlew testDebugUnitTest assembleDebug lintDebug
```

發版:第一次先由本人在 Git Bash 執行 `bash mobile/scripts/setup-signing.sh` 與 `bash mobile/scripts/setup-drive.sh`。之後改 `mobile/android/gradle.properties` 的 `VERSION_NAME`,推送 `mobile-v<版號>` 的 tag,通過檢查的 APK 會放到 Google Drive 與 GitHub Release。發版後把 `docs/PHONE.md` 的下載連結改成新版(遊戲裡的 QR 碼連到這一頁,網址不要改)。

## 重新產生山區資料

`data/` 底下的各路線由 `data/source/` 與內政部 DTM 產生,已放進 repo;只有修改路線、支線、路況、建物或修路面的參數時才需要重跑。需要 [uv](https://docs.astral.sh/uv/)。

```powershell
uv run tools\build_mountain_data.py yushan
uv run tools\build_mountain_data.py qilai
uv run tools\build_mountain_data.py daba        # 其他路線改用 data\ 底下的資料夾名稱
```

第一次會下載南投縣 DTM(約 63 MB)到 `build\dtm` 並比對雜湊;奇萊南華另需花蓮縣 DTM(約 69 MB),其餘路線用全台的不分幅檔(約 263 MB),大霸群峰還有補缺口用的 Copernicus DEM(約 37 MB)。`route.json` 含 OpenStreetMap 衍生資料(ODbL),把執行檔交給別人之前,要備妥這份資料的提供方式。

高程與公開 GPS 軌跡的比對在 `docs/<路線>-gps-check.md`。地形或景物有明顯變化的路段在 `data/source/<路線>.json` 標為 `unbroken`,走到時不略過。

## 沿途風光

描述在 `data/<路線>/sights.json`,照片在同資料夾的 `photos/`,出處在 `docs/<路線>-sights.md`。新增一處時寫明 `refs`;文中說看得到某座山,就列進 `sees`,測試會依地形檢查是否真的看得到。

## 路線包

路線與主程式分開:每條路線是一個只含資料的 zip。隨附的在遊戲資料夾的 `routes\`,玩家匯入的在 `%APPDATA%\PCGameHiking\routes`;同一條路線取版本較新的。

加入新路線:

1. 寫 `data/source/<id>.json` 與 `<id>-osm.json`,產生 `data/<id>/`。
2. 在 `data/<id>/` 加上:
   - `pack.json`:`format`(目前為 1)、`id`(小寫英文、數字、底線)、`name`(與 `route.json` 相同)、`version`、`order`(清單中的順序)。
   - `sights.json` 與 `photos/<風光 id>.jpg`(712×400);風光 id 不可與其他路線重複。
   - `credits.json`:這條路線的資料與照片來源。
   - 空的 `.gdignore`,Godot 才不會把照片匯入執行檔。
3. 打包並檢查,產生 `build\<id>.zip`,匯入遊戲就能走,不需要改程式:

```powershell
tools\pack_route.ps1 -Id myroute
```

放在 `data/` 裡的路線,下次遊戲發版時也會隨附。

### 發行與更新路線

1. 把 `data/<id>/pack.json` 的 `version` 加一(新路線從 1 開始),提交並推送。
2. 推送 tag `route-<id>-v<版本>`,例如 `route-yushan-v2`。
3. 檢查通過後會建立 Release,並自動在 main 提交新的 `routes.json`;之後本機要先 `git pull`。

遊戲的「檢查更新」讀的就是 main 上的 `routes.json`,發行後約五分鐘內會看到。這個檔由發行流程維護,不要手改。

需要新的建物外觀或設施時,加在 `scripts/trail/trail_works.gd` 與 `rules/route_pack.gd` 的清單並重發主程式;舊版遊戲匯入這種路線時,會請玩家先更新。

## 重新產生植物與登山者

`assets/nature/` 與 `assets/hiker/` 已放進 repo,只有要換樹種、改造型時才需要重跑。需要 Blender 5.3;原始模型約 570 MB,會下載到指定資料夾。

```powershell
blender -b --python tools\build_scenery.py -- build\polyhaven
blender -b --python tools\build_hiker.py
```

重跑後若是新檔案,匯入設定要改成 VRAM 壓縮並開啟 mipmap,否則遠處會閃爍。

## 發版

1. 修改 `project.godot` 的 `config/version`(版號只寫在這裡),提交並推送。
2. 在 GitHub Actions 手動執行 Release(保持 dry_run 開啟),確認全部通過。
3. 推送同版號的 tag,例如 `v0.1.0`。檢查通過後會自動建立 Release。

已用過的 tag 不重用;有問題就發下一個修正版。

壓縮檔內附 `update.bat`:玩家執行後會下載最新的 Release、比對雜湊並換掉舊檔。v0.2.0 以前的資料夾沒有這個檔,把新版壓縮檔裡的 `update.bat` 與 `update.ps1` 放進去即可使用。

## 加入素材

放進 `assets/` 的第三方檔案登記在 `assets/credits.json`,`data/` 的登記在該路線的 `data/<id>/credits.json`(名稱、作者、來源網址、授權、檔案),否則單元測試會失敗。登記後會自動出現在「資料來源」頁。
