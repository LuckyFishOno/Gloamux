"""Bilingual deep guide pages for the Gloamux website.

All technical facts match the shipped Gloamux Free documentation (README.md, USER-GUIDE.md,
and DATA-PROTECTION.md). Imported by build-site.py.
"""

GUIDES = [
    {
        "slug": "migrate/xshell-mobaxterm",
        "icon": "import",
        "related": ["rdp-ssh-tunnel", "cli", "security"],
        "en": {
            "nav_title": "Xshell & MobaXterm migration",
            "card_summary": "Bring sessions from Xshell, MobaXterm, PuTTY, OpenSSH, and CSV into a native Mac app.",
            "title": "Xshell & MobaXterm Alternative for Mac — Import Sessions into Gloamux",
            "description": "Switch from Xshell, MobaXterm, or PuTTY on macOS. See how Gloamux imports sessions, folders, jump hosts, and port forwards on Apple silicon.",
            "h1": "Xshell & MobaXterm Alternative for Mac",
            "lede": "Gloamux rebuilds the daily SSH, SFTP, and remote desktop workflows of Xshell and MobaXterm as a native macOS app for Apple silicon, with a previewed importer for existing session trees.",
            "sections": [
                {
                    "h2": "Why Mac users look for an Xshell or MobaXterm replacement",
                    "p": [
                        "Engineers moving from Windows to macOS often miss having a folder tree of saved servers, split terminals with broadcast input, a live SFTP file browser next to the shell, and RDP or VNC desktops in one window instead of juggling three separate apps.",
                        "Gloamux is built natively with Swift, SwiftUI, and AppKit (with a Rust remote desktop engine) for macOS 14 or later on Apple silicon. It focuses on SSH, SFTP, SCP, FTP/FTPS, RDP, VNC, serial, Telnet, Mosh, containers, and pods—without requiring an account or telemetry.",
                    ],
                },
                {
                    "h2": "Supported session import formats",
                    "p": [
                        "Open <strong>New connection › Import sessions</strong> in the toolbar (or <strong>+ › Import</strong> in the session tree) to preview everything before it is added.",
                    ],
                    "table": {
                        "headers": ["Source", "Accepted files", "What Gloamux preserves"],
                        "rows": [
                            ["Xshell", "Session file, folder of sessions, or supported .xts backup", "Folder hierarchy, hosts, ports, usernames, proxies, and jump settings"],
                            ["MobaXterm", ".mxtsessions or MobaXterm.ini", "Folder tree, hosts, ports, users; SSH gateways become jump host sessions"],
                            ["PuTTY & KiTTY", "Registry export (.reg)", "Saved sessions, SSH proxies as jump hosts, and saved port forwards"],
                            ["OpenSSH", "~/.ssh/config or custom config file", "Host aliases, hostnames, ports, users, identity files, and ProxyJump"],
                            ["CSV", "Any CSV with a host column", "Optional folder, name, port, username, protocol, identity file, proxy, and jump"],
                            ["Gloamux", ".gloamuxsessions export", "Full connection catalog structure without passwords"],
                        ],
                    },
                },
                {
                    "h2": "Step-by-step migration workflow",
                    "ol": [
                        "Export your sessions from Xshell (<code>.xts</code> or session folder), MobaXterm (<code>.mxtsessions</code>), PuTTY (<code>.reg</code>), or locate <code>~/.ssh/config</code>.",
                        "In Gloamux, choose <strong>New connection › Import sessions</strong> and select the exported file or folder.",
                        "Review the preview sheet: Gloamux lists imported folders, skipped entries, and items that need attention—such as Windows key paths like <code>C:\\Users\\...</code> that should be pointed to your Mac key files.",
                        "Confirm import. When you connect to each host for the first time, verify its host key and sign in with your SSH key, <code>ssh-agent</code>, Secure Enclave key, or password.",
                    ],
                    "callout": "Passwords are never imported from third-party exports. After your first successful sign-in, Gloamux can seal the password on your Mac behind the Secure Enclave or store it in the optional master-password vault.",
                },
                {
                    "h2": "Exporting or backing up your sessions later",
                    "p": [
                        "You are not locked in. Choose <strong>+ › Export all sessions</strong> (or right-click a folder for <strong>Export folder</strong>) to write a <code>.gloamuxsessions</code> file, a CSV file, or an OpenSSH config. Exports never contain passwords or private key contents.",
                    ],
                    "code": "gloamux sessions import ~/Downloads/sessions.mxtsessions\ngloamux sessions export ~/Desktop/servers.csv",
                },
                {
                    "h2": "Honest limits to check before switching",
                    "ul": [
                        "<strong>Apple silicon only:</strong> Gloamux requires macOS 14 or later on an M1 or newer Mac. Intel Macs are not supported.",
                        "<strong>No Windows-only tools:</strong> Gloamux does not copy Windows-specific utilities such as Cygwin shells or bundled Windows network tools; X11 forwarding uses XQuartz on macOS.",
                        "<strong>Notarization status:</strong> The free GitHub release is ad hoc signed and not notarized, so macOS asks for one-time approval in System Settings › Privacy &amp; Security › Open Anyway.",
                    ],
                },
            ],
        },
        "zh": {
            "nav_title": "Xshell 與 MobaXterm 遷移",
            "card_summary": "把 Xshell、MobaXterm、PuTTY、OpenSSH 與 CSV 連線匯入原生 Mac App。",
            "title": "Mac 上的 Xshell 與 MobaXterm 替代方案：匯入連線到 Gloamux",
            "description": "從 Windows 的 Xshell、MobaXterm 或 PuTTY 換到 Mac？了解 Gloamux 如何匯入連線資料夾、跳板機與連接埠轉送，並提供原生 SSH、SFTP 與 RDP 工作區。",
            "h1": "Mac 上的 Xshell 與 MobaXterm 替代方案",
            "lede": "Gloamux 把 Xshell 與 MobaXterm 常用的 SSH、SFTP 與遠端桌面工作流程重做成 Apple silicon 原生 macOS App，並提供匯入前預覽，讓你把既有連線樹直接帶過來。",
            "sections": [
                {
                    "h2": "為什麼許多工程師在 Mac 上尋找 Xshell／MobaXterm 替代工具",
                    "p": [
                        "從 Windows 換到 macOS 後，最常懷念的是「左側連線資料夾樹 ＋ 並排終端與多格同步輸入 ＋ 跟著終端切換的 SFTP 檔案側欄 ＋ 分頁裡的 RDP／VNC 遠端桌面」，不用在三四個 App 之間來回切換。",
                        "Gloamux 以 Swift、SwiftUI、AppKit 與 Rust 遠端桌面引擎原生開發，支援 macOS 14 以上的 Apple silicon Mac，整合 SSH、SFTP、SCP、FTP／FTPS、RDP、VNC、Serial、Telnet、Mosh、容器與 Kubernetes pod，不需帳號也沒有遙測。",
                    ],
                },
                {
                    "h2": "支援匯入的格式與保留項目",
                    "p": [
                        "在工具列點選<strong>新連線 › 匯入連線</strong>（或連線樹的 <strong>+ › 匯入</strong>），匯入前會先顯示完整預覽。",
                    ],
                    "table": {
                        "headers": ["來源工具", "支援檔案", "Gloamux 會保留的設定"],
                        "rows": [
                            ["Xshell", "連線檔、連線資料夾，或支援的 .xts 備份檔", "資料夾層級、主機、埠號、帳號、代理與跳板設定"],
                            ["MobaXterm", ".mxtsessions 或 MobaXterm.ini", "資料夾樹、主機、埠號、帳號；SSH gateway 會轉成跳板機連線"],
                            ["PuTTY 與 KiTTY", "登錄檔匯出（.reg）", "已存連線、SSH 代理轉為跳板機，並保留連接埠轉送規則"],
                            ["OpenSSH", "~/.ssh/config 或其他設定檔", "Host 別名、主機位址、埠號、帳號、金鑰路徑與 ProxyJump"],
                            ["CSV", "含 host 欄位的 CSV 檔", "可選 folder、name、port、username、protocol、identity file、proxy 與 jump"],
                            ["Gloamux", ".gloamuxsessions 匯出檔", "完整連線目錄結構（不含密碼）"],
                        ],
                    },
                },
                {
                    "h2": "三步驟完成匯入",
                    "ol": [
                        "從 Xshell（<code>.xts</code> 或連線資料夾）、MobaXterm（<code>.mxtsessions</code>）、PuTTY（<code>.reg</code>）匯出檔案，或直接使用 <code>~/.ssh/config</code>。",
                        "在 Gloamux 選擇<strong>新連線 › 匯入連線</strong>並挑選檔案或資料夾。",
                        "檢查預覽清單：Gloamux 會列出要匯入的資料夾、略過的項目，以及需要調整的設定（例如原本在 Windows 上的金鑰路徑 <code>C:\\Users\\...</code>）。",
                        "確認匯入。第一次連上每台主機時確認主機金鑰指紋，接著以 SSH 金鑰、<code>ssh-agent</code>、Secure Enclave 金鑰或密碼登入即可。",
                    ],
                    "callout": "基於安全原則，Gloamux 不會從第三方匯出檔匯入密碼。首次成功登入後，密碼會以這台 Mac 的 Secure Enclave 金鑰加密封存，或存進選用的主密碼保管庫。",
                },
                {
                    "h2": "隨時也能匯出或透過命令列批次處理",
                    "p": [
                        "連線資料不會被綁死在 App 裡。透過 <strong>+ › 匯出所有連線</strong>（或對資料夾按右鍵<strong>匯出資料夾</strong>），就能輸出成 <code>.gloamuxsessions</code>、CSV 或 OpenSSH 設定檔，且永遠不包含密碼與私鑰內容。",
                    ],
                    "code": "gloamux sessions import ~/Downloads/sessions.mxtsessions\ngloamux sessions export ~/Desktop/servers.csv",
                },
                {
                    "h2": "切換前請先確認的限制",
                    "ul": [
                        "<strong>僅支援 Apple silicon：</strong>需要 macOS 14 以上與 M1 或更新的 Mac，不支援 Intel Mac。",
                        "<strong>不照搬 Windows 專屬工具：</strong>不包含 Cygwin 或 Windows 專屬網路小工具；X11 轉送在 macOS 上搭配 XQuartz 使用。",
                        "<strong>首次開啟授權：</strong>GitHub 免費版採 ad hoc 簽署、尚未經 Apple 公證，第一次開啟須在「系統設定 › 隱私權與安全性」按一次「強制打開」。",
                    ],
                },
            ],
        },
    },
    {
        "slug": "mcp",
        "icon": "sparkles",
        "related": ["cli", "security", "migrate/xshell-mobaxterm"],
        "en": {
            "nav_title": "AI agents (MCP)",
            "card_summary": "Let Claude Code or other MCP clients reach allowed SSH sessions with your review and zero key exposure.",
            "title": "Gloamux MCP Server: Let Claude Code & AI Agents Use SSH Safely",
            "description": "Connect Claude Code and MCP-compatible AI agents to your SSH servers through gloamux mcp. Review commands before they run, keep passwords and keys in Gloamux, and protect production.",
            "h1": "Gloamux MCP Server for AI Agents",
            "lede": "gloamux mcp is a local Model Context Protocol server built into Gloamux. You choose which saved SSH sessions an agent can see, review commands before they run, and keep passwords and private keys inside Gloamux.",
            "sections": [
                {
                    "h2": "How gloamux mcp keeps credentials off the agent",
                    "p": [
                        "When an AI coding agent needs to inspect logs or check a service on a remote server, handing it raw SSH keys or unrestricted shell access is risky. Gloamux sits in the middle: sign-in happens inside Gloamux, every allowed session is opt-in, and recognized secrets are redacted before output goes back to the agent.",
                        "Agent access is off by default until you turn it on in <strong>Settings › Agents</strong>.",
                    ],
                },
                {
                    "h2": "Setup in three steps",
                    "ol": [
                        "Open <strong>Gloamux › Settings › Agents</strong> and enable <strong>Allow AI agents</strong>.",
                        "Register <code>gloamux mcp</code> in your agent's MCP configuration. For Claude Code, run the command below.",
                        "Under <strong>Allowed sessions</strong>, add the specific saved sessions the agent may see (or right-click a session in the tree and choose <strong>Allow AI agents</strong>).",
                    ],
                    "code": "claude mcp add gloamux -- /Applications/Gloamux.app/Contents/Resources/bin/gloamux mcp",
                },
                {
                    "h2": "Available MCP tools",
                    "table": {
                        "headers": ["Tool", "What it does", "Review behavior"],
                        "rows": [
                            ["list_sessions", "Lists allowed saved sessions by name, destination, and open tabs", "Allowed sessions only; never returns passwords or keys"],
                            ["open_session", "Opens an allowed session in Gloamux or focuses its tab", "Sign-in and Touch ID stay inside Gloamux"],
                            ["read_shared_output", "Reads terminal text you explicitly shared via Terminal › Share with Agents", "User-selected excerpts, secret-redacted first"],
                            ["run_command", "Runs a command over SSH beside your terminal and returns output + exit status", "Waits for review unless session enables read-only auto-run (never in production)"],
                            ["propose_command", "Proposes a command to type directly into your live terminal", "Always waits for review; output stays in your terminal until shared"],
                            ["get_proposal", "Polls a pending or running proposal for its final status and output", "Pending proposals expire after 15 minutes"],
                        ],
                    },
                },
                {
                    "h2": "Review rules, read-only allowlist, and production gate",
                    "ul": [
                        "<strong>Human review by default:</strong> Every <code>run_command</code> and <code>propose_command</code> shows the agent name, session, destination, reason, and exact command line until you click <strong>Run</strong>. When Gloamux is in the background, it sends a macOS notification without stealing focus.",
                        "<strong>Optional read-only auto-run:</strong> Per allowed session, you can enable <strong>Read-only commands</strong> for a strict allowlist (<code>cat</code>, <code>date</code>, <code>df</code>, <code>du</code>, <code>free</code>, <code>grep</code>, <code>head</code>, <code>hostname</code>, <code>id</code>, <code>ls</code>, <code>lsblk</code>, <code>lscpu</code>, <code>nproc</code>, <code>ps</code>, <code>pwd</code>, <code>stat</code>, read-only <code>systemctl</code> subcommands, <code>tail</code>, <code>uname</code>, <code>uptime</code>, <code>w</code>, <code>wc</code>, <code>which</code>, <code>who</code>, <code>whoami</code>) with plain arguments only—no pipes, redirection, variables, globs, or chained commands.",
                        "<strong>Production always asks:</strong> Sessions tagged <strong>Production</strong> never auto-run any command.",
                        "<strong>Bounded output and redaction:</strong> Output returned by <code>run_command</code> is capped at 64 KB, stripped of terminal escape sequences, and scrubbed for recognized secrets. At most 20 commands can queue at once, and every request—including refusals—is logged in <strong>Activity</strong>.",
                    ],
                },
                {
                    "h2": "MCP vs. the gloamux command line",
                    "p": [
                        "<code>gloamux mcp</code> enforces allowed sessions, command review, secret redaction, and activity logging. The <code>gloamux</code> CLI runs with your own full user access (for example, <code>gloamux tabs read</code> returns unredacted terminal text and <code>gloamux tabs run</code> types without MCP review). If an agent also has local shell access and you want to hold it to MCP rules, deny <code>gloamux</code> commands in that agent's own permission settings.",
                    ],
                },
            ],
        },
        "zh": {
            "nav_title": "AI 代理（MCP）",
            "card_summary": "透過 gloamux mcp 讓 Claude Code 等 AI 代理安全連上允許的 SSH 主機，指令先審核、金鑰不外流。",
            "title": "Gloamux MCP 伺服器：讓 Claude Code 等 AI 代理安全操作 SSH",
            "description": "了解如何用 gloamux mcp 把 Claude Code 與支援 MCP 的 AI 代理接到你的 SSH 主機：只看得到你允許的連線、指令先經你審核、正式環境一律攔截、密碼與私鑰永不離開 Gloamux。",
            "h1": "讓 AI 代理安全連上伺服器的 Gloamux MCP",
            "lede": "gloamux mcp 是內建在 Gloamux 的本機 Model Context Protocol 伺服器。你可以指定代理看得到哪些 SSH 連線、每條指令先在 App 裡審核才執行，密碼與私鑰永遠不會交給代理。",
            "sections": [
                {
                    "h2": "為什麼要透過 Gloamux 而不是直接把 SSH 金鑰交給代理",
                    "p": [
                        "當寫程式的 AI 代理需要上遠端主機查 log 或確認服務狀態時，直接給它私鑰或無限制的 shell 權限風險很高。Gloamux 作為中間層：登入與 Touch ID 都在 Gloamux 內完成、每個允許的連線都由你手動開啟，回傳給代理的輸出也會先經過祕密遮蔽。",
                        "代理存取預設完全關閉，必須到<strong>設定 › AI 代理</strong>手動啟用。",
                    ],
                },
                {
                    "h2": "三步驟完成設定",
                    "ol": [
                        "打開<strong>Gloamux › 設定 › AI 代理</strong>，開啟<strong>允許 AI 代理</strong>。",
                        "把 <code>gloamux mcp</code> 加進代理的 MCP 設定。若使用 Claude Code，直接執行以下指令即可。",
                        "在<strong>允許的連線</strong>點選<strong>加入</strong>，或在連線樹對單一連線按右鍵選<strong>允許 AI 代理</strong>。",
                    ],
                    "code": "claude mcp add gloamux -- /Applications/Gloamux.app/Contents/Resources/bin/gloamux mcp",
                },
                {
                    "h2": "提供的 MCP 工具",
                    "table": {
                        "headers": ["工具名稱", "用途", "審核與安全機制"],
                        "rows": [
                            ["list_sessions", "列出你允許的連線名稱、目的地與開啟中的分頁", "只顯示允許的連線，絕不回傳密碼或金鑰"],
                            ["open_session", "在 Gloamux 開啟允許的連線或切到該分頁", "登入與驗證全在 Gloamux 內完成"],
                            ["read_shared_output", "讀取你透過「終端 › 分享給 AI 代理」主動分享的文字", "由你挑選段落，先遮蔽已辨識祕密"],
                            ["run_command", "在同一個 SSH 連線旁執行指令並回傳輸出與結束碼", "預設等審核；僅在允許唯讀自動執行的非正式環境免審"],
                            ["propose_command", "提議把指令輸入你正在看的終端分頁", "一律等審核；輸出留在終端，除非你主動分享"],
                            ["get_proposal", "查詢等待審核或執行中的請求狀態與結果", "超過 15 分鐘未審核自動逾期失效"],
                        ],
                    },
                },
                {
                    "h2": "審核規則、唯讀白名單與正式環境防護",
                    "ul": [
                        "<strong>預設逐條審核：</strong>每筆 <code>run_command</code> 與 <code>propose_command</code> 都會顯示代理名稱、連線、目的地、理由與完整指令，按<strong>執行</strong>才會送出。Gloamux 在背景時會發系統通知，不會搶走你正在打字的視窗焦點。",
                        "<strong>可選唯讀自動執行：</strong>可針對個別連線開啟<strong>唯讀指令</strong>，僅允許嚴格白名單（<code>cat</code>、<code>date</code>、<code>df</code>、<code>du</code>、<code>free</code>、<code>grep</code>、<code>head</code>、<code>hostname</code>、<code>id</code>、<code>ls</code>、<code>lsblk</code>、<code>lscpu</code>、<code>nproc</code>、<code>ps</code>、<code>pwd</code>、<code>stat</code>、唯讀 <code>systemctl</code> 子指令、<code>tail</code>、<code>uname</code>、<code>uptime</code>、<code>w</code>、<code>wc</code>、<code>which</code>、<code>who</code>、<code>whoami</code>）且僅限單純參數，不含管線、重導向、變數、萬用字元或串接指令。",
                        "<strong>正式環境一律詢問：</strong>標記為 <strong>Production（正式環境）</strong>的連線永遠不會自動執行任何指令。",
                        "<strong>輸出上限與紀錄：</strong><code>run_command</code> 回傳上限為 64 KB，會先移除終端控制字元並遮蔽已辨識祕密；最多同時排隊 20 筆待審請求，所有請求（包含拒絕紀錄）都留在<strong>活動</strong>清單，並可隨時一鍵<strong>撤銷所有存取</strong>。",
                    ],
                },
                {
                    "h2": "MCP 與 gloamux 命令列的權限差異",
                    "p": [
                        "<code>gloamux mcp</code> 會強制套用允許清單、審核流程、祕密遮蔽與活動紀錄；而本機的 <code>gloamux</code> 命令列則擁有與使用者相同的完整權限（例如 <code>gloamux tabs read</code> 會直接回傳終端文字、<code>gloamux tabs run</code> 不經 MCP 審核）。如果代理本身有執行本機 shell 的權限，想強制它走 MCP 規則，請在代理自己的權限設定中停用 <code>gloamux</code> 指令。",
                    ],
                },
            ],
        },
    },
    {
        "slug": "rdp-ssh-tunnel",
        "icon": "desktop",
        "related": ["migrate/xshell-mobaxterm", "security", "cli"],
        "en": {
            "nav_title": "RDP & VNC over SSH",
            "card_summary": "Open Windows RDP and macOS VNC desktops in a Gloamux tab through an SSH tunnel without exposing ports.",
            "title": "Mac RDP & VNC Remote Desktop Over SSH Tunnel — Gloamux Guide",
            "description": "Connect from macOS to Windows Remote Desktop (RDP with NLA) or VNC and macOS Screen Sharing inside a tab, optionally tunneled through any saved SSH jump host.",
            "h1": "RDP & VNC Remote Desktops Over SSH on Mac",
            "lede": "Gloamux opens Windows RDP (with Network Level Authentication) and VNC or macOS Screen Sharing directly in a tab, and can route the entire desktop session through a saved SSH connection.",
            "sections": [
                {
                    "h2": "Why tunnel RDP or VNC through SSH",
                    "p": [
                        "Exposing TCP 3389 (RDP) or TCP 5900 (VNC) directly to the internet is unsafe, and classic VNC password authentication does not encrypt the desktop stream itself. Routing the desktop through a saved SSH session lets you keep desktop ports bound to private networks while reusing your existing SSH keys, jump hosts, and host-key checks.",
                    ],
                },
                {
                    "h2": "How to connect in Gloamux",
                    "ol": [
                        "Choose <strong>File › New connection</strong> (⇧⌘N) and expand <strong>RDP</strong> (Windows Remote Desktop) or <strong>VNC</strong>.",
                        "Enter the target host, port, and account credentials. Turn on <strong>Remember password</strong> if you want Gloamux to seal the password after the first successful sign-in.",
                        "Under <strong>Through SSH</strong>, select a saved SSH session (for example, your bastion or jump host). Gloamux opens a dedicated SSH tunnel for that desktop tab without starting unrelated saved port forwards.",
                        "Click <strong>Connect</strong>. For RDP, Gloamux verifies the server's certificate before sign-in; for SSH tunnels, host-key verification and any interactive sign-in prompts appear directly in the desktop pane.",
                    ],
                },
                {
                    "h2": "Display, quality, and clipboard options",
                    "table": {
                        "headers": ["Option", "Behavior"],
                        "rows": [
                            ["RDP resolution", "Follows the pane size dynamically, or locks to a fixed resolution scaled to fit"],
                            ["Optimize for Retina displays", "Available when fitting the RDP desktop to the window"],
                            ["Connection quality", "Ranges from Best quality (LAN) to Fastest (slow network)"],
                            ["Share clipboard", "Copies and pastes text in both directions for both RDP and VNC"],
                            ["Full screen & reconnect", "Pane header includes a full-screen button; dropped sessions reconnect when Reconnect automatically is on"],
                        ],
                    },
                },
                {
                    "h2": "Protocol security & honest limits",
                    "ul": [
                        "<strong>VNC transport encryption:</strong> macOS Screen Sharing encrypts Mac account sign-in credentials, whereas classic VNC password authentication does not encrypt desktop traffic—use <strong>Through SSH</strong> whenever connecting across untrusted networks.",
                        "<strong>Device redirection not included:</strong> Printers, smart cards, audio, microphones, cameras, and local shared folders are not redirected into RDP sessions.",
                        "<strong>Native performance:</strong> The remote desktop engine is built in Rust and bundled inside Gloamux, keeping terminal tabs, SFTP file transfers, and remote desktops in one workspace.",
                    ],
                },
            ],
        },
        "zh": {
            "nav_title": "RDP／VNC 走 SSH 通道",
            "card_summary": "不用對外開 3389 或 5900 連接埠，在 Gloamux 分頁裡透過 SSH 通道連 Windows RDP 與 VNC。",
            "title": "Mac 透過 SSH 通道連線 Windows RDP 與 VNC 遠端桌面 — Gloamux 指南",
            "description": "用 Mac 原生開啟 Windows RDP（支援 NLA 與憑證檢查）及 VNC／macOS 螢幕共享，並可直接套用已存的 SSH 連線作為加密通道。",
            "h1": "在 Mac 上透過 SSH 通道開啟 RDP 與 VNC 遠端桌面",
            "lede": "Gloamux 能在分頁中直接開啟具 Network Level Authentication 的 Windows RDP，以及 VNC 與 macOS 螢幕共享，並可將整段遠端桌面流量透過已存的 SSH 連線加密轉送。",
            "sections": [
                {
                    "h2": "為什麼建議讓 RDP／VNC 走 SSH 通道",
                    "p": [
                        "把 TCP 3389（RDP）或 TCP 5900（VNC）直接暴露在公網風險極高，而且傳統 VNC 密碼驗證本身不加密畫面傳輸。在 Gloamux 裡把桌面連線套上既有的 SSH 連線，就能沿用原本的金鑰、跳板機與主機金鑰檢查，不必另開防火牆規則或手動下 <code>ssh -L</code>。",
                    ],
                },
                {
                    "h2": "設定與連線步驟",
                    "ol": [
                        "按 <strong>檔案 › 新連線</strong>（⇧⌘N），展開 <strong>RDP</strong>（Windows 遠端桌面）或 <strong>VNC</strong>。",
                        "填入目標主機、埠號與帳號；若勾選<strong>記住密碼</strong>，首次登入成功後會加密保存在這台 Mac。",
                        "在<strong>透過 SSH</strong> 欄位選擇一個已儲存的 SSH 連線（例如跳板機）。Gloamux 只會為這個桌面分頁建立專用通道，不會啟動該 SSH 連線原本的其他連接埠轉送。",
                        "按下<strong>連線</strong>。RDP 登入前會驗證伺服器憑證；走 SSH 通道時，主機金鑰確認與登入互動問題都會直接在桌面窗格內顯示。",
                    ],
                },
                {
                    "h2": "畫面解析度、連線品質與剪貼簿選項",
                    "table": {
                        "headers": ["項目", "說明"],
                        "rows": [
                            ["RDP 解析度", "可隨窗格大小自動調整，或指定固定解析度並等比縮放"],
                            ["為 Retina 顯示器最佳化", "選擇符合視窗大小時可開啟高解析度顯示"],
                            ["連線品質", "從「最佳畫質（區域網路）」到「最快（慢速網路）」可調"],
                            ["共用剪貼簿", "RDP 與 VNC 皆支援雙向文字複製貼上"],
                            ["全螢幕與自動重連", "窗格標題列提供全螢幕按鈕；開啟自動重連時斷線會自動恢復"],
                        ],
                    },
                },
                {
                    "h2": "安全注意事項與目前限制",
                    "ul": [
                        "<strong>VNC 傳輸加密：</strong>macOS 螢幕共享的 Mac 帳號登入會加密憑證，但傳統 VNC 密碼驗證不加密桌面串流，跨網連線時務必啟用<strong>透過 SSH</strong>。",
                        "<strong>不轉送周邊裝置：</strong>目前不支援印表機、智慧卡、音效、麥克風、相機與本機共用資料夾轉送。",
                        "<strong>整合工作區：</strong>遠端桌面引擎以 Rust 原生建置並內嵌於 Gloamux，與 SSH 終端、SFTP 傳檔共用同一套連線樹與分頁。",
                    ],
                },
            ],
        },
    },
    {
        "slug": "cli",
        "icon": "terminal",
        "related": ["mcp", "migrate/xshell-mobaxterm", "security"],
        "en": {
            "nav_title": "Command line (CLI)",
            "card_summary": "Script saved sessions, SFTP transfers, tabs, port forwards, runbooks, and settings with gloamux.",
            "title": "Gloamux CLI Reference — Script SSH, SFTP, Tabs & Port Forwards on Mac",
            "description": "Control Gloamux from zsh or bash with the gloamux command line: manage saved sessions, transfer files over SFTP/SCP/FTPS, open split tabs, start port forwards, and run Markdown runbooks.",
            "h1": "Gloamux Command-Line Interface (CLI)",
            "lede": "Gloamux.app bundles the gloamux command (and gloam as a short alias) so you can script sessions, SFTP transfers, live tabs, port forwards, runbooks, and settings from any Mac shell.",
            "sections": [
                {
                    "h2": "Add gloamux to your PATH",
                    "p": [
                        "Management commands output structured JSON and return standard exit codes: <code>0</code> for success, <code>1</code> for failure, <code>2</code> for invalid usage, and <code>130</code> when interrupted with Ctrl-C. Run <code>gloamux COMMAND --help</code> for every option.",
                    ],
                    "code": 'export PATH="/Applications/Gloamux.app/Contents/Resources/bin:$PATH"\n\n# Enable zsh completion\nsource <(gloamux completion zsh)',
                },
                {
                    "h2": "Core command groups",
                    "table": {
                        "headers": ["Command", "Key operations"],
                        "rows": [
                            ["gloamux sessions", "list, show, mkdir, add, edit, options, add-other, serial-ports, rename, move, remove, env, auth, cert, from-sftp, import, export"],
                            ["gloamux ssh SESSION", "Open a saved SSH session directly in your terminal (--password-stdin, --vault-password-stdin, --host-key)"],
                            ["gloamux files OP --session S", "ls, pwd, stat, get, put, mkdir, mv, rm, rmdir, chmod over SFTP, SCP, FTP, or FTPS (--recursive, --resume, --overwrite, --json)"],
                            ["gloamux sftp SESSION", "Interactive or scripted sftp commands, or paste a full gateway sftp command with --command"],
                            ["gloamux tabs", "list, show, open, connect, local, select, split, broadcast, multiexec, read, send, run, log, zmodem, highlights (needs running app)"],
                            ["gloamux forwards", "list, add, remove saved rules; live-list, start, stop running local, remote, or dynamic SOCKS forwards"],
                            ["gloamux commands / triggers / runbooks", "Manage quick commands, regex output triggers, and Markdown runbooks"],
                            ["gloamux hosts / history", "Inspect or trust host keys, discover Bonjour/Tailscale/AWS hosts, list or export Session Log records"],
                            ["gloamux settings / appearance / layout", "Read or change app settings, pick any of 73 themes, switch layouts, or toggle the dropdown window"],
                            ["gloamux mcp / agents", "Serve MCP on stdio for AI agents; inspect status, activity history, or revoke access"],
                        ],
                    },
                },
                {
                    "h2": "Practical shell examples",
                    "code": 'gloamux sessions add "Work server" ssh server.example.com deploy\ngloamux sessions options "Work server" jump=Bastion,Inner\ngloamux sessions env "Work server" production\ngloamux ssh "Work server"\ngloamux files get --session "Work server" /var/log/app.log ./app.log\ngloamux files put --session "Work server" ./build.tar.gz /srv/releases/ --overwrite\ngloamux tabs list\ngloamux forwards start TAB_ID local 8080 localhost 80\ngloamux hosts discover tailscale\ngloamux settings set terminal.font-size 14',
                },
                {
                    "h2": "Security boundaries in the CLI",
                    "ul": [
                        "<strong>No secrets in arguments:</strong> The CLI never prints saved passwords and never accepts passwords as plain command-line flags; use the running app or <code>--password-stdin</code> when needed.",
                        "<strong>Respects workspace lock:</strong> While a Gloamux window is locked (⌃⌘L), CLI commands cannot read, type into, or alter its tabs.",
                        "<strong>Separate workspaces:</strong> Pass <code>--workspace PATH</code> to target an isolated workspace folder for testing or automation.",
                    ],
                },
            ],
        },
        "zh": {
            "nav_title": "命令列（CLI）速查",
            "card_summary": "用 gloamux 指令以腳本管理連線、SFTP 傳檔、分頁、連接埠轉送、執行手冊與設定。",
            "title": "Gloamux 命令列（CLI）速查：用腳本控制 SSH、SFTP、分頁與連接埠轉送",
            "description": "整理 Gloamux 內附 gloamux（與縮寫 gloam）命令列用法：管理已存連線、SFTP／SCP／FTPS 續傳、操作即時分頁、啟動連接埠轉送與自動補全。",
            "h1": "Gloamux 命令列（CLI）速查",
            "lede": "Gloamux.app 內附 gloamux 指令（以及短別名 gloam），讓你在 zsh 或 bash 裡直接用腳本管理連線、傳檔、操作開著的分頁、連接埠轉送、執行手冊與設定。",
            "sections": [
                {
                    "h2": "加入 PATH 與開啟指令補全",
                    "p": [
                        "管理指令皆輸出 JSON，並回傳標準結束碼：<code>0</code> 成功、<code>1</code> 失敗、<code>2</code> 用法錯誤、<code>130</code> 為 Ctrl-C 中斷。執行 <code>gloamux 指令 --help</code> 可看詳細參數。",
                    ],
                    "code": 'export PATH="/Applications/Gloamux.app/Contents/Resources/bin:$PATH"\n\n# 啟用 zsh 補全\nsource <(gloamux completion zsh)',
                },
                {
                    "h2": "主要指令群組",
                    "table": {
                        "headers": ["指令", "主要操作"],
                        "rows": [
                            ["gloamux sessions", "list、show、mkdir、add、edit、options、add-other、serial-ports、rename、move、remove、env、auth、cert、from-sftp、import、export"],
                            ["gloamux ssh SESSION", "直接在目前終端開啟已儲存的 SSH 連線（支援 --password-stdin、--vault-password-stdin、--host-key）"],
                            ["gloamux files OP --session S", "透過 SFTP、SCP、FTP 或 FTPS 執行 ls、pwd、stat、get、put、mkdir、mv、rm、rmdir、chmod（支援 --recursive、--resume、--overwrite、--json）"],
                            ["gloamux sftp SESSION", "互動式或管線輸入 sftp 指令，也可用 --command 匯入整段閘道 sftp 指令"],
                            ["gloamux tabs", "list、show、open、connect、local、select、split、broadcast、multiexec、read、send、run、log、zmodem、highlights（需 App 開啟中）"],
                            ["gloamux forwards", "list、add、remove 已存規則；live-list、start、stop 進行中的本機、遠端或 SOCKS 動態轉送"],
                            ["gloamux commands / triggers / runbooks", "管理快速指令、正規表達式輸出觸發規則與 Markdown 執行手冊"],
                            ["gloamux hosts / history", "查看或信任主機金鑰、探索 Bonjour／Tailscale／AWS 主機、查詢或匯出連線歷史"],
                            ["gloamux settings / appearance / layout", "讀寫設定、切換 73 種配色主題、切換版面或呼叫下拉視窗"],
                            ["gloamux mcp / agents", "以 stdio 啟動 MCP 伺服器給 AI 代理，或查詢狀態、活動紀錄與撤銷存取"],
                        ],
                    },
                },
                {
                    "h2": "常用指令範例",
                    "code": 'gloamux sessions add "Work server" ssh server.example.com deploy\ngloamux sessions options "Work server" jump=Bastion,Inner\ngloamux sessions env "Work server" production\ngloamux ssh "Work server"\ngloamux files get --session "Work server" /var/log/app.log ./app.log\ngloamux files put --session "Work server" ./build.tar.gz /srv/releases/ --overwrite\ngloamux tabs list\ngloamux forwards start TAB_ID local 8080 localhost 80\ngloamux hosts discover tailscale\ngloamux settings set terminal.font-size 14',
                },
                {
                    "h2": "命令列的安全邊界",
                    "ul": [
                        "<strong>參數不傳明文密碼：</strong>命令列絕不列印已存密碼，也不收明文密碼旗標；必要時請透過執行中的 App 或 <code>--password-stdin</code> 傳遞。",
                        "<strong>遵循工作區鎖定：</strong>當 Gloamux 視窗已鎖定（⌃⌘L）時，命令列無法讀取、輸入或變更其分頁。",
                        "<strong>獨立工作區：</strong>加上 <code>--workspace PATH</code> 即可指向獨立資料夾，適合自動化腳本與測試。",
                    ],
                },
            ],
        },
    },
    {
        "slug": "security",
        "icon": "shield",
        "related": ["mcp", "rdp-ssh-tunnel", "cli"],
        "en": {
            "nav_title": "Security & data protection",
            "card_summary": "How Gloamux protects passwords with Secure Enclave, guards production servers, and stays telemetry-free.",
            "title": "Gloamux Security & Data Protection — Secure Enclave, Vault & Zero Telemetry",
            "description": "Transparent breakdown of Gloamux's macOS security model: Secure Enclave AES-GCM password sealing, optional master-password vault, host key verification, production guard rails, and zero telemetry.",
            "h1": "Security & Data Protection in Gloamux",
            "lede": "Gloamux requires no account and sends no analytics or telemetry. Your connections, keys, and passwords stay on your Mac under documented storage boundaries.",
            "sections": [
                {
                    "h2": "What network connections Gloamux makes",
                    "p": [
                        "Aside from the servers you explicitly open, Gloamux makes only two optional background network checks, both of which you can turn off in Settings:",
                    ],
                    "ul": [
                        "<strong>Saved-host reachability dots:</strong> Opens and closes a TCP connection to visible saved SSH ports every few minutes without signing in. Turn off in <strong>Settings › Safety › Show host reachability</strong>.",
                        "<strong>Daily update check:</strong> Checks GitHub over HTTPS via Sparkle (with system profiling disabled) and installs only DMGs whose EdDSA signature matches the embedded public key. Turn off in <strong>Settings › General › Check for updates automatically</strong>.",
                    ],
                },
                {
                    "h2": "How credentials and SSH keys are protected",
                    "table": {
                        "headers": ["Store", "Protection mechanism"],
                        "rows": [
                            ["Saved sign-ins (saved-sign-ins.json)", "Sealed with AES-GCM (entry ID bound as associated data) under a key derived via HKDF-SHA256 from a Secure Enclave P-256 key agreement; usable only on that Mac"],
                            ["Optional password vault (password-vault.json)", "AES-GCM entries sealed under a key derived from your master password (PBKDF2-HMAC-SHA256, 210,000 iterations)"],
                            ["Secure Enclave SSH key", "Non-exportable P-256 signing key generated inside Apple's Secure Enclave"],
                            ["Per-session Touch ID & clipboard clear", "New connections enable Touch ID confirmation by default; copied passwords clear from the clipboard after 60 seconds"],
                            ["Private file permissions", "Workspace folder ~/Library/Application Support/Gloamux is 0700 and data files are written 0600"],
                        ],
                    },
                },
                {
                    "h2": "Operational guard rails for servers",
                    "ul": [
                        "<strong>SSH host key verification &amp; history:</strong> First connections display the host fingerprint; a changed key blocks connection and opens a side-by-side comparison. Every trust or replacement decision is recorded in <strong>Settings › Safety › Host key history</strong>.",
                        "<strong>Environment tags &amp; risky-command confirmation:</strong> Tag sessions or folders as Production, Staging, Test, or Development. Risky patterns (such as <code>rm -rf</code>, <code>shutdown</code>, <code>DROP TABLE</code>, <code>kubectl delete</code>, <code>terraform destroy</code>) pause for confirmation in selected environments.",
                        "<strong>Clipboard &amp; inline image safety:</strong> Remote OSC 52 clipboard writes are off by default (and remote programs can never read your clipboard). Kitty inline image transfers that reference local files or shared memory are refused.",
                        "<strong>Workspace lock (⌃⌘L):</strong> Covers every terminal in the window until unlocked with Touch ID or your Mac password, blocking CLI and MCP agent actions on those tabs while locked.",
                    ],
                },
                {
                    "h2": "Documented limits & transparency",
                    "p": [
                        "Gloamux publishes a full <a href=\"https://github.com/LuckyFishOno/Gloamux/blob/main/docs/en/DATA-PROTECTION.md\">Data Protection inventory</a> listing both current protections and known gaps—including that session catalogs and known-hosts files are plaintext <code>0600</code> JSON (without passwords), that the free release is ad hoc signed rather than Apple notarized, and that pattern-based secret redaction cannot guarantee catching unknown secret formats.",
                    ],
                },
            ],
        },
        "zh": {
            "nav_title": "安全與資料保護",
            "card_summary": "透明說明 Secure Enclave 密碼封存、主密碼保管庫、正式環境防護與零遙測設計。",
            "title": "Gloamux 安全與資料保護：Secure Enclave、密碼庫與零遙測架構",
            "description": "完整檢視 Gloamux 的 macOS 安全架構：Secure Enclave AES-GCM 密碼加密、選用主密碼保管庫、主機金鑰紀錄、正式環境危險指令攔截與零遙測。",
            "h1": "Gloamux 的安全與資料保護架構",
            "lede": "Gloamux 不需要註冊帳號，也不傳送任何分析或遙測資料。你的連線、金鑰與密碼都留在這台 Mac，並有公開透明的資料保護盤點文件。",
            "sections": [
                {
                    "h2": "Gloamux 會發出哪些網路連線",
                    "p": [
                        "除了你主動開啟的伺服器連線之外，Gloamux 只會進行兩項可關閉的背景檢查：",
                    ],
                    "ul": [
                        "<strong>已存主機可連線狀態燈：</strong>每隔幾分鐘對連線樹可見的 SSH 埠做一次不登入的 TCP 探測。可在<strong>設定 › 安全 › 顯示主機連線狀態</strong>關閉。",
                        "<strong>每日更新檢查：</strong>透過 Sparkle 經 HTTPS 向 GitHub 查詢版本（停用系統資訊回報），且只安裝通過內嵌 EdDSA 公鑰驗簽的 DMG。可在<strong>設定 › 一般 › 自動檢查更新</strong>關閉。",
                    ],
                },
                {
                    "h2": "密碼與 SSH 金鑰如何保護",
                    "table": {
                        "headers": ["儲存項目", "保護方式"],
                        "rows": [
                            ["已儲存登入（saved-sign-ins.json）", "以 Secure Enclave P-256 金鑰協商經 HKDF-SHA256 衍生的金鑰做 AES-GCM 加密（並綁定項目 ID），只能在原本這台 Mac 解開"],
                            ["選用主密碼保管庫（password-vault.json）", "以主密碼透過 PBKDF2-HMAC-SHA256（210,000 次迭代）衍生金鑰做 AES-GCM 加密"],
                            ["Secure Enclave SSH 金鑰", "產生於 Apple Secure Enclave 內的 P-256 簽章金鑰，私鑰無法匯出"],
                            ["逐次連線 Touch ID 與剪貼簿自動清除", "新連線預設開啟 Touch ID 確認；複製的密碼 60 秒後自動從剪貼簿清除"],
                            ["私密檔案權限", "資料夾 ~/Library/Application Support/Gloamux 為 0700，設定與紀錄檔一律以 0600 寫入"],
                        ],
                    },
                },
                {
                    "h2": "伺服器操作防呆與工作區防護",
                    "ul": [
                        "<strong>SSH 主機金鑰驗證與歷史紀錄：</strong>首次連線會顯示指紋；金鑰異動時立即阻擋並並列比對新舊指紋，每次信任或替換都記在<strong>設定 › 安全 › 主機金鑰歷史</strong>。",
                        "<strong>環境標籤與危險指令確認：</strong>可將連線或資料夾標成 Production、Staging、Test 或 Development；在指定環境下執行危險指令（如 <code>rm -rf</code>、<code>shutdown</code>、<code>DROP TABLE</code>、<code>kubectl delete</code>、<code>terraform destroy</code>）會先跳出確認。",
                        "<strong>剪貼簿與內嵌圖片安全：</strong>遠端 OSC 52 寫入剪貼簿預設關閉（且遠端程式永遠無法讀取剪貼簿）；拒絕會讀取本機檔案或共享記憶體的 kitty 圖片傳輸。",
                        "<strong>工作區鎖定（⌃⌘L）：</strong>立即遮蔽所有終端直到以 Touch ID 或 Mac 密碼解鎖；鎖定期間命令列與 MCP AI 代理皆無法讀取或操作該視窗分頁。",
                    ],
                },
                {
                    "h2": "公開透明的已知限制",
                    "p": [
                        "我們在 GitHub 公開完整的<a href=\"https://github.com/LuckyFishOno/Gloamux/blob/main/docs/zh-TW/DATA-PROTECTION.md\">資料保護盤點文件（DATA-PROTECTION）</a>，誠實列出目前防護與待補強項目——包含連線目錄與 known-hosts 目前為 <code>0600</code> 純文字 JSON（不含密碼）、免費版目前採 ad hoc 簽署尚未經 Apple 公證，以及規則式祕密遮蔽無法保證涵蓋未知格式的祕密。",
                    ],
                },
            ],
        },
    },
]
