# Gloamux

[English](README.md) · [繁體中文](README.zh-TW.md) · [官方網站](https://gloamux.gloamkit.net/zh-tw/)

**macOS 原生的 SSH、檔案傳輸與遠端桌面工作區。**

目前版本：**Gloamux 1.9.4 (build 29)**。

Gloamux 把伺服器收進同一個視窗：連線用資料夾整理，終端可以並排，伺服器的檔案就在 shell 旁邊，Windows 或 Mac 桌面也能開在分頁裡。它是以 Swift 打造的 Mac 原生 App，資料全部留在你的 Mac 上，並附有 `gloamux` 命令列。

> **免費下載。** 原始碼公開供檢視，尚未採用開源授權，[查看授權說明](#授權狀態)。

<p align="center">
  <a href="https://github.com/LuckyFishOno/Gloamux/releases/latest"><img alt="最新版本" src="https://img.shields.io/github/v/release/LuckyFishOno/Gloamux?display_name=tag"></a>
  <img alt="macOS 14+" src="https://img.shields.io/badge/macOS-14%2B-black?logo=apple&logoColor=white">
  <img alt="Apple 晶片" src="https://img.shields.io/badge/Apple%20silicon-M1%2B-black?logo=apple&logoColor=white">
  <img alt="Swift" src="https://img.shields.io/badge/Swift-SwiftUI%20%2B%20AppKit-F05138?logo=swift&logoColor=white">
  <img alt="Rust" src="https://img.shields.io/badge/Rust-RDP%20engine-000000?logo=rust&logoColor=white">
</p>

<p align="center">
  <img src="docs/assets/gloamux-workspace.png" width="1320" alt="Gloamux 的連線樹有 Production、Staging 和 Lab 資料夾，兩個終端左右並排，右側是配色面板" />
</p>

<p align="center">
  <a href="https://github.com/LuckyFishOno/Gloamux/releases/latest/download/Gloamux.dmg"><strong>下載 Gloamux</strong></a>
  ·
  <a href="https://gloamux.gloamkit.net/zh-tw/">官方網站</a>
  ·
  <a href="docs/zh-TW/USER-GUIDE.md">使用手冊</a>
  ·
  <a href="#安裝">安裝</a>
  ·
  <a href="#命令列">命令列</a>
  ·
  <a href="https://github.com/LuckyFishOno/Gloamux/issues">回報問題</a>
</p>

## 為什麼用它？

Gloamux 給用 Mac 管伺服器、又不想同時開終端、SFTP 工具、遠端桌面 App 和一份主機清單的人。它參考 Xshell、MobaXterm 這類工具的工作方式，重新做成 Mac 原生 App。

| 你得到什麼 | 為什麼重要 |
| --- | --- |
| **所有連線放在同一個工作區** | SSH、SFTP、FTP/FTPS、RDP、VNC、序列埠、Telnet、Mosh、容器和 Pod 都在同一棵資料夾樹裡。 |
| **配合工作方式的終端** | 分頁、拖曳分割窗格、同時輸入到所有窗格，以及 73 組配色。 |
| **檔案就在 shell 旁邊** | 像 Finder 的檔案側欄會跟著目前的窗格，另有雙欄傳輸畫面。 |
| **登入一次就好** | 密碼只留在這台 Mac，由 Secure Enclave 保護，也可以另用主密碼保護的密碼庫。 |
| **正式環境的防護** | 為環境加上標籤，高風險指令在正式伺服器執行前先確認。 |
| **可寫腳本** | `gloamux` 命令列提供連線、終端和檔案操作。 |
| **AI 代理，由你審核** | 透過本機 MCP 伺服器，Claude Code 等代理只能使用你允許的連線；它的指令要等你在 Gloamux 裡看過才會執行（你可以讓單純的唯讀指令直接執行），也拿不到任何密碼或金鑰。 |
| **預設就重視隱私** | 不用帳號、沒有遙測。已存主機的連通性探測和更新檢查，都能各自在設定中關閉。 |

## 畫面

<p align="center">
  <img src="docs/assets/gloamux-workspace.gif" width="1000" alt="在終端機輸入指令、把第二台伺服器並排、切換主題，再到雙欄畫面下載檔案，並打開連線歷史" />
</p>

把伺服器並排、切換主題，再到雙欄傳輸畫面用可續傳的佇列搬檔案。

<p align="center">
  <img src="docs/assets/gloamux-sftp.gif" width="1000" alt="貼上一次 sftp 指令、存成連線，以及伺服器登入時的提問" />
</p>

遇到只允許 `sftp` 加 session key 的閘道，指令只要貼一次。Gloamux 會存成連線並傳完指令裡的檔案，之後只問新的 key，而且不會儲存它。

<p align="center">
  <img src="docs/assets/gloamux-history.png" width="1000" alt="連線歷史列出每次連線，選取的一筆依序顯示跳板、連接埠轉送、指令與檔案" />
</p>

每次連線都會留下一筆紀錄：時間、對象、經過哪些跳板、執行過的指令、傳輸或變更的檔案，以及怎麼結束。可以搜尋、直接看，也可以下載成紀錄檔。

<p align="center">
  <img src="docs/assets/gloamux-agents.gif" width="1000" alt="代理的唯讀 grep 自動執行，接著 gzip 指令在審核視窗中顯示代理、連線、目的地與原因，等待按下執行" />
</p>

Claude Code 等 AI 代理只能使用你允許的連線。單純的唯讀指令可以自動執行，窗格會顯示一則提示；其他指令都要等你按 **執行**，輸出和結束碼再交回給代理。

<p align="center">
  <img src="docs/assets/gloamux-new-connection.png" width="1320" alt="新連線分頁展開 RDP 區段，顯示解析度、Retina、連線品質和剪貼簿選項" />
</p>

新連線列出本機、SSH、RDP、VNC 和其他連線。遠端桌面可以走 SSH 通道，並選擇解析度、Retina 繪製和連線品質。

## 功能

- **終端** · 分頁、拖曳分割窗格、本機 shell、點擊移動指令中的游標、Shell 整合（提示字元標記、指令狀態、通知）、搜尋、記錄檔、會遮住密碼的終端文字錄影、視窗錄影（MP4 或 MOV），以及 73 組配色。鍵盤拷貝模式、貼上歷史、每行時間戳記、sixel、iTerm2 與 kitty 內嵌圖片、`sz` 與 `rz`（ZMODEM），以及用快速鍵叫出的下拉視窗。
- **SSH** · 密碼，Ed25519、ECDSA、RSA 金鑰，`ssh-agent`、Secure Enclave 金鑰、鍵盤互動式（PAM）登入、以 session key 取代使用者名稱的閘道、依序列出最多八層跳板並顯示每一跳的連線路徑、SOCKS 和 HTTP 代理、連接埠轉發、代理轉發、透過 XQuartz 的 X11，以及給舊伺服器和網路設備用的「相容」金鑰交換設定。
- **檔案** · 跟著目前窗格的檔案側欄、可續傳佇列的雙欄傳輸畫面、快速查看，以及用 Mac App 編輯遠端檔案，支援 SFTP、SCP、FTP 和 FTPS。貼上一次 `sftp` 指令就能存成連線。
- **遠端桌面** · 在 Gloamux 分頁裡使用 RDP（含網路層級驗證）和 VNC（含 macOS 螢幕共享），可走 SSH 通道並共用剪貼簿。
- **瀏覽器面板** · 終端旁的瀏覽器，用 Safari 的引擎（WebKit）顯示，網頁以分頁排在面板標題列，寬度可以拖曳調整，登入狀態只放在記憶體，直到 Gloamux 結束。
- **其他連線** · 序列埠、Telnet、Mosh、Docker 容器、Kubernetes Pod 和 AWS Systems Manager 工作階段。
- **連線歷史** · 每次連線都有一筆紀錄，包含執行的指令、跳板、連接埠轉送和檔案，可檢視、搜尋或下載。
- **安全** · Production、Staging、Test、Development 標籤，高風險指令確認，主機金鑰檢視與紀錄，以及鎖定工作區。
- **帶著連線過來** · 可從 Xshell、MobaXterm、PuTTY 或 KiTTY、OpenSSH 和 CSV 匯入，匯出時不含密碼。也能用 Bonjour、Tailscale 和 AWS 找主機。
- **自動化** · 快速指令、輸出觸發、Markdown 操作手冊、指令面板、Spotlight、捷徑和 `gloamux://` 連結。
- **AI 代理** · `gloamux mcp` 讓代理列出和開啟你允許的連線、讀取你分享的輸出，並在你看過後執行指令、拿回輸出和結束碼。你可以讓指定連線的單純唯讀指令自動執行（正式環境除外），每個請求都會留在活動紀錄裡。
- **調成你要的樣子** · 預設、經典和工作台三種版面，可調整的應用程式字級，介面提供英文、繁體中文、簡體中文、日文和西班牙文。

[使用手冊](docs/zh-TW/USER-GUIDE.md)逐步說明每項功能，並列出所有選單項目、快捷鍵、設定和指令。

## 安裝

Gloamux 需要 macOS 14 以上、Apple 晶片的 Mac（M1 或更新）。

1. 下載最新的 [`Gloamux.dmg`](https://github.com/LuckyFishOno/Gloamux/releases/latest/download/Gloamux.dmg)。
2. 打開磁碟映像檔，把 **Gloamux.app** 拖到 **Applications**。
3. 從「應用程式」打開 **Gloamux**。

## 第一次開啟

下載的版本沒有經過 Apple 公證，所以第一次開啟時 macOS 會要你確認一次。如果 macOS 顯示 **無法打開「Gloamux」**：

1. 按 **完成**。
2. 打開 **系統設定 › 隱私權與安全性**，捲到 **安全性**。
3. 在 Gloamux 那一列按 **強制打開**，如果要求就驗證身分，再按 **打開**。

之後 Gloamux 就能正常開啟，並透過 **Gloamux › 檢查更新** 自己更新。

## 開始使用

- 選 **檔案 › 新連線**（⇧⌘N），再選本機、SSH、RDP、VNC 或其他連線。⌘T 開啟本機終端。
- 密碼登入成功後按 **儲存**，連線就會留在連線管理裡，之後雙擊即可開新分頁。
- 把分頁拖到窗格邊緣就能分割。⌘D 和 ⇧⌘D 分割目前的窗格。
- 工具列的 **檔案** 按鈕開啟伺服器的檔案，**檔案傳輸** 開啟雙欄畫面。
- 從工具列的 **新連線** 選單 › **匯入連線** 匯入既有的連線。

## 命令列

App 內附 `gloamux` 指令，`gloam` 是它的簡寫：

```sh
export PATH="/Applications/Gloamux.app/Contents/Resources/bin:$PATH"

gloamux sessions list
gloamux ssh "Work server"
gloamux files get --session "Work server" /var/log/app.log ./app.log
gloamux tabs run TAB_ID "uptime"
```

執行 `gloamux --help`，或看使用手冊的[命令列一覽](docs/zh-TW/USER-GUIDE.md#20-命令列一覽)。

### AI 代理（MCP）

在 **設定 › AI 代理** 開啟它，選擇代理可以使用的連線，再把那裡顯示的指令加到代理，例如：

```sh
claude mcp add gloamux -- /Applications/Gloamux.app/Contents/Resources/bin/gloamux mcp
```

代理能做什麼、審核怎麼運作，請見使用手冊的[AI 代理](docs/zh-TW/USER-GUIDE.md#15-ai-代理mcp)。

## 從原始碼建置

需要含 macOS SDK 的 Xcode，以及 Rust 1.94 以上。

```sh
git clone https://github.com/LuckyFishOno/Gloamux.git
cd Gloamux
./Gloamux/scripts/package-app.sh
open build/Gloamux.app
```

原始碼結構和測試請見[開發指南](docs/zh-TW/DEVELOPMENT.md)。

## 隱私

Gloamux 的資料都放在你的 Mac 上（`~/Library/Application Support/Gloamux`），不用帳號，也不送出分析或遙測。密碼由 Secure Enclave 或可選的主密碼密碼庫保護，匯出時不含密碼。詳情請見[資料保護](docs/zh-TW/DATA-PROTECTION.md)。

## 文件

每份文件都有英文版和繁體中文版，分別放在 [`docs/en`](docs/en) 和 [`docs/zh-TW`](docs/zh-TW)。

| 文件 | 內容 |
|---|---|
| [使用手冊](docs/zh-TW/USER-GUIDE.md) | 逐步說明每項功能，並附選單、快捷鍵、設定和指令一覽 |
| [資料保護](docs/zh-TW/DATA-PROTECTION.md) | Gloamux 儲存哪些資料、如何保護 |
| [開發指南](docs/zh-TW/DEVELOPMENT.md) | 原始碼結構、架構、測試和第三方授權聲明 |
| [路線圖](docs/zh-TW/ROADMAP.md) | 每個版本加了什麼，以及接下來的工作 |
| [驗證紀錄](docs/zh-TW/VERIFICATION.md) | 每個版本測了哪些項目 |
| [發布流程](docs/zh-TW/RELEASING.md) | 建置 DMG 和發布新版 |
| [配色清單](docs/zh-TW/THEME-INVENTORY.md) | 內建配色主題的來源 |

## 授權狀態

Gloamux 目前提供免費下載試用；Gloamux 尚未採用 MIT 或其他開源授權。公開原始碼供檢視；第三方元件仍適用各自的授權，詳見[第三方授權聲明](docs/zh-TW/DEVELOPMENT.md#第三方授權聲明)。
