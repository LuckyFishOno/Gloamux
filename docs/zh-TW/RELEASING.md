# Gloamux 發布流程

[English](../en/RELEASING.md) · [繁體中文](RELEASING.md) · [回 README](../../README.zh-TW.md)

目前版本：**Gloamux 1.1.0**。本流程涵蓋本機審閱、驗證與發布；建置套件不代表已授權 push、發布 release、改寫歷史或部署網站。

## 版本規則

| 欄位 | 目前版本 | 下一個修正版範例 |
|---|---|---|
| Release 名稱 | `Gloamux 1.1.0` | `Gloamux 1.1.1` |
| Git tag | `v1.1.0` | `v1.1.1` |
| App 版本（`CFBundleShortVersionString`） | `1.1.0` | `1.1.1` |
| 發布 build（`GloamuxReleaseBuild`） | `1` | `2` |
| 更新序號（`CFBundleVersion` 與 `sparkle:version`） | `1` | `2` |

- **小版本修改：`1.1.x`。** 問題修正與小幅調整遞增第三段，例如 `1.1.0 → 1.1.1 → 1.1.2`。
- **大版本修改：`1.x`。** 較大幅度的修改遞增第二段，第三段歸零，例如 `1.1.2 → 1.2.0 → 1.3.0`。
- 正式 App 版本與 tag 一律保留三段數字；`1.x` 表示版本系列，實際發布寫成 `1.2.0`。進入下一系列後，小修改沿該系列遞增，例如 `1.2.0 → 1.2.1`。
- Release 名稱、更新標題、README 版本行與發布 commit 標題只寫 `Gloamux 版本`，不加 `(build N)`。
- 發布 build 從 1 起算，每發布一次加一，跨 App 版本持續累加。它是技術資訊，保留在 release 建置資訊與本機產物目錄。
- Sparkle 用內部更新序號排序，與顯示版本分開。Free 的 `CFBundleVersion` 和 `sparkle:version` 都使用 release build。同一把金鑰簽署的每次發布都要遞增。
- `package-app.sh` 的預設值應對應正在準備的版本，本機建置沿用這些值。不重用已發布 tag，也不替換已發布封裝；有問題時推出下一個修正版與 build。

## 準備環境

使用 macOS 14 以上的 Apple 晶片 Mac、Xcode、Rust 1.94 以上、Python 3、GitHub CLI 與 macOS 標準打包工具。以 `gh auth status` 確認可存取 `LuckyFishOno/Gloamux`。

EdDSA 私鑰必須位於登入鑰匙圈的 `Gloamux-Free-20261209-final` 帳號，公鑰必須符合 `package-app.sh` 的 `update_key`。建置過一次後可檢查：

```sh
/tmp/gloamux-build/artifacts/sparkle/Sparkle/bin/generate_keys --account Gloamux-Free-20261209-final -p
```

每個新 DMG 都由 `appcast.sh` 產生新的簽章，重新簽署不需要更換金鑰。私鑰不可放入 repository、主控台紀錄、說明或建置產物。以 Sparkle 的 `generate_keys -x` 備份至密碼管理工具。更換金鑰必須另有遷移計畫，因為已安裝 App 只信任內建公鑰。

## 1. 準備發布內容

確認本機與遠端狀態，保留無關修改。英文與繁體中文文件一起更新：

- `package-app.sh`：App 版本與發布 build 預設值。
- 兩份 README：`**Gloamux 版本**` 版本行、主要功能、平台與安裝條件。
- `USER-GUIDE`：使用者行為、選單、快捷鍵、設定與 CLI，名稱須和 App 一致。
- `ROADMAP`：已包含的功能與維護範圍，不把開發階段當成公開版本歷史。
- `DATA-PROTECTION`：儲存資料、機密、輸出路徑與尚存保護缺口。
- `DEVELOPMENT`：架構、偏好設定、腳本與測試說明。
- `VERIFICATION`：實際結果、日期、外部條件造成的跳過、既有驗證與待測事項，不把過去結果當成本次重測。
- 網站產生器與輸出：兩種語言的產品資訊一致；本機產生不代表部署。
- 截圖：需要反映目前介面時才更新，以拋棄式工作區與範例主機操作，不能帶有個資或機密。

建置產物、憑證與本機代管資料留在 repo 之外。檢查 `git diff --stat`、`git diff --check`、相對連結及封裝 CLI 說明。

## 2. 建置供審閱的套件

尚未 commit 的本機審閱使用：

```sh
Gloamux/scripts/release.sh build 1.1.1 2 --preview
```

`--preview` 允許本機修改，不會 push、建立 tag、發布或刪除 GitHub 資料。仍會檢查 App 預設值、tag 未使用、已發布更新序號、簽署金鑰、測試、App 與 DMG。只有相同來源已通過測試時才能使用 `--skip-tests`。

產物位於 `build/release/1.1.1-2/`：`Gloamux.app`、`Gloamux.dmg`、校驗碼、自我測試輸出與 `source.sha256`。來源指紋涵蓋已追蹤及未忽略的新檔案，包括路徑、內容、符號連結目標與可執行權限，不依賴 commit 歷史。打包期間來源異動會停止，發布時來源與封裝不一致也會停止。

檢查包含 Swift／Rust 測試、版本欄位、更新網址與金鑰、每日檢查、Sparkle framework、深度簽章、arm64 執行檔、自我測試 9/9、CLI 版本、DMG 內容、Applications 連結、映像與 SHA-256。外部測試條件不足可跳過，但必須如實記錄。依[開發指南](DEVELOPMENT.md#功能檢查)在隔離 App 副本執行封裝功能檢查。

## 3. 審閱、commit 與 push

把具體修改、版本說明、套件與驗證結果交給擁有者檢查。若約定先審閱才發布，必須等明確授權。發布 commit 標題例如 `Release Gloamux 1.1.1`。

一般發布使用乾淨的 `main`、正常 commit 與 `git push origin main`。日常維護不可強制推送或刪除 releases／tags。一次性的 repository 重設須另外取得擁有者授權，並緊接在獲准的 push 前執行；`release.sh` 不包含這項操作。

打包後若來源或文件變更，必須重建。僅把完全相同的來源記錄為 commit，不會讓來源指紋失效。

## 4. 準備版本說明

英文說明放在 `build/release/1.1.1-2/notes.md`。版本說明介紹產品與使用者功能：

```markdown
**Gloamux 1.1.1** is a native macOS workspace for SSH, file transfers, and remote desktops.

## Included
- Saved connections, terminal tabs and splits, and three workspace layouts.
- SFTP, SCP, FTP/FTPS, remote editing, and resumable file transfers.
- RDP and VNC, SSH jump hosts, proxies, forwarding, and X11.
- Session Log、Runbook、命令列，以及可選的 AI 代理 MCP 存取。

## Installation
1. Open **Gloamux.dmg** and drag **Gloamux.app** onto **Applications**.
2. Open Gloamux from Applications.
3. If macOS blocks the first launch, use **System Settings › Privacy & Security › Open Anyway**.

Requires macOS 14 or later and an Apple silicon Mac. The app is ad hoc signed and is not notarized.

## Validation
Record the actual Swift/Rust counts, external skips, packaged checks, and remaining limits.
```

不用自行加建置資訊段落；發布時自動附上發布 build、更新序號、架構、最低 macOS、commit 與 DMG 校驗碼。

## 5. 取得授權後發布

```sh
Gloamux/scripts/release.sh publish 1.1.1 2 build/release/1.1.1-2/notes.md
```

腳本要求乾淨的 `main`、符合預設值與來源指紋、未使用的 tag、比已發布清單大的更新序號、正確鑰匙圈金鑰、未變動的 DMG、README 版本一致，以及遠端 `main` 和本機 HEAD 相同。網路或驗證失敗都會停止發布。

它透過 GitHub Markdown API 產生說明 HTML，重新以 EdDSA 簽署 DMG，產生並驗證 `appcast.xml`，建立 `v1.1.1`，名稱為 **Gloamux 1.1.1**，附上 DMG 與更新清單，並標為 latest。最後檢查最新下載網址與更新序號。

## 6. 驗證發布

讀取 release 頁面，檢查下載與 SHA-256，並從上一個已安裝版本執行 **Gloamux › 檢查更新**，確認下載、簽章驗證、替換、重新啟動，以及連線和設定保留。更新清單或單元測試通過，不代表已完成更新安裝。回報實際執行與未完成的部分。

網站部署是獨立操作，需要授權。

## 排錯

| 失敗 | 處理 |
|---|---|
| Tag 已存在或更新序號未增加 | 選下一個修正版與發布 build，不可默默重用 tag。 |
| 網路、登入或清單錯誤 | 修復存取後重試，不可視為沒有既有版本。 |
| 預設值或 README 不一致 | 同步兩種語言與打包預設值，重新建置。 |
| 鑰匙圈金鑰缺少或不同 | 匯入正確私鑰備份，不可默默輪替金鑰。 |
| 來源指紋或 DMG 校驗不一致 | 從審閱後的來源重建，不可修改指紋繞過檢查。 |
| 遠端 main 不同 | 確認遠端修改，只在授權後 push；來源變更須重建。 |
| 測試失敗 | 檢查失敗並單獨重跑，區分外部條件問題與產品缺陷，真正的缺陷須先修復。 |
| 更新附檔無法取得 | 檢查 release 附檔並等待 GitHub 傳播，不可宣稱更新已安裝。 |
