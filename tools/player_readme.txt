行山

解壓縮後執行 PCGameHiking.exe,不需要安裝,也不需要網路。

第一次開啟時,Windows 可能顯示「Windows 已保護您的電腦」,因為執行檔沒有數位簽章。
確認檔案來源後,按「其他資訊」→「仍要執行」。

畫面不順時,在主選單把畫質改成「低」。

畫面異常或打不開時,在這個資料夾開啟命令提示字元,執行:
  PCGameHiking.exe --rendering-driver opengl3

存檔與設定位於 %APPDATA%\PCGameHiking,更新不會動到。

更新:關閉遊戲後執行 update.bat,會下載最新版並換掉舊檔,完成後開啟遊戲。
專案不公開時,電腦要先安裝 GitHub CLI 並用有權限的帳號執行過 gh auth login。

本遊戲不可作為實際登山導航。
授權文件在 licenses 資料夾。
