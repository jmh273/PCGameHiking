# Design

## Context

做法參考 VoiceTranscribe 的 `release/update-download.ps1`(由 personal-dev-kit 的 `windows-release` 範本延伸)。kit 範本目前沒有下載進度。

## Decisions

- **以串流分段讀寫,每 3 秒印一行**。PowerShell 5.1 內建的進度條會讓下載變得很慢,所以維持關閉。VoiceTranscribe 每 10 秒一行;本遊戲只有約 60 MB,10 秒可能一行都看不到。
- **寫在 `update.ps1` 內,不另外分檔**。這裡的批次檔只負責啟動,拆檔只會增加要一起替換的檔案。
- **連線與每次讀取的上限都是 60 秒**,超過視為中斷。
- **收到的大小與宣告不同就視為中斷**,與雜湊不符分開說明,因為處理方式不同:前者檢查網路,後者重新下載。
- **權杖只送給 GitHub API**。轉址到下載空間時,.NET 會移除授權標頭。

## Risks / Trade-offs

- [由舊版更新時仍使用舊的更新程式] → 這次更新看不到進度,下一次起才有。
