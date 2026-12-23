# 行山

3D 台灣登山決策遊戲(Godot 4.7.2,Windows)。目前可以沿玉山主峰線從塔塔加走到主峰。

規劃在 `openspec/`。不可作為實際登山導航。

## 環境

- Windows 10/11,PowerShell 5.1 以上。
- Godot 4.7.2 與 Windows 匯出範本:由下面的安裝腳本下載並比對雜湊,安裝到 `C:\tools\godot\4.7.2` 與 `%APPDATA%\Godot\export_templates`。範本整包約 1.28 GB,只保留需要的檔案。
- Godot 裝在別處時,把環境變數 `GODOT` 設為 `*_console.exe` 的路徑。

腳本被執行原則擋下時,先在同一個視窗執行 `Set-ExecutionPolicy -Scope Process Bypass`。

## 指令(PowerShell,專案根目錄)

```powershell
tools\setup_godot.ps1      # 安裝 Godot(只需一次)
tools\test.ps1             # 單元測試
tools\build_windows.ps1    # 產出 build\PCGameHiking-v<版號>-windows-x64.zip
tools\smoke_windows.ps1    # 檢查打包後的執行檔
```

`tools\smoke_windows.ps1 -Shots <資料夾>` 會改以視窗模式執行並存下截圖。

## 重新產生山區資料

`data/yushan/` 由 `data/source/` 與內政部 DTM 產生,已放進 repo;只有修改路線、地標或修路面的參數時才需要重跑。需要 [uv](https://docs.astral.sh/uv/)。

```powershell
uv run tools\build_mountain_data.py yushan
```

第一次會下載南投縣 DTM(約 63 MB)到 `build\dtm` 並比對雜湊。`route.json` 含 OpenStreetMap 衍生資料(ODbL),把執行檔交給別人之前,要備妥這份資料的提供方式。

## 發版

1. 修改 `project.godot` 的 `config/version`(版號只寫在這裡),提交並推送。
2. 在 GitHub Actions 手動執行 Release(保持 dry_run 開啟),確認全部通過。
3. 推送同版號的 tag,例如 `v0.1.0`。檢查通過後會自動建立 Release。

已用過的 tag 不重用;有問題就發下一個修正版。

## 加入素材

放進 `assets/` 或 `data/` 的第三方檔案都要登記在 `assets/credits.json`(名稱、作者、來源網址、授權、檔案),否則單元測試會失敗。登記後會自動出現在「資料來源」頁。
