# 與 personal-dev-kit `mobile:android-release` 範本的差異

生成方式:2026-12-25 以 kit 0.11.1 的渲染器生成(`--feature drive`)。workflow 與 `app/build.gradle` 的原生改法沿用 EasyHome 的版本。原始碼中的 `[KIT-DIFF n]` 與下表對應。

| # | 檔案 | 範本 | 這裡 | 理由 |
| --- | --- | --- | --- | --- |
| 1 | `.github/workflows/mobile-release.yml` | Node 與 web 層的步驟 | 刪除 | 純原生 |
| 2 | 同上,以及 `app/build.gradle` | 版號讀 `mobile/package.json` | 讀 `mobile/android/gradle.properties` 的 `VERSION_NAME` | 不需要 Node |
| 3 | `app/build.gradle` | `apply plugin` | `plugins {}` 套用 AGP 與 Kotlin | 版本集中在 root |
| 4 | 同上 | `aaptOptions` | 刪除,只開 `buildConfig` | 沒有 web 資產;畫面少,不用 Compose |
| 5 | 同上 | `compileOptions` 只有 encoding | Java 與 Kotlin 目標都是 17 | 要一致 |
| 6 | 同上 | Capacitor 相依 | 只有 JUnit | 不需要其他函式庫 |
| 7 | workflow 的建置步驟 | 只有 `assembleRelease` | 先跑 `testDebugUnitTest` | 發版前確認計步與封包格式 |
| 8 | workflow 的建立 Release 步驟 | 沒有 `--latest` | 加 `--latest=false` | Latest 留給遊戲本體 |

簽章與 Drive 腳本、`verify-apk.sh`、各道閘門都沒有改。
