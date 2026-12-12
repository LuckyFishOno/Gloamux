#!/usr/bin/env python3
"""Build the Gloamux website pages from one template.

Writes public/index.html (English, the default), public/zh-tw/index.html (Traditional Chinese),
public/sitemap.xml, and public/llms.txt. Edit the text in PAGES, then run:

    python3 scripts/build-site.py
"""
import hashlib
import re
import html
import json
from pathlib import Path

from guides_data import GUIDES

SITE = "https://gloamux.gloamkit.net"
REPO = "https://github.com/LuckyFishOno/Gloamux"
DMG = REPO + "/releases/latest/download/Gloamux.dmg"
RELEASED = "2026-12-08"
MODIFIED = "2026-12-11"
PUBLIC = Path(__file__).resolve().parent.parent / "public"

ICON = {
    "download": '<path d="M12 4v11m0 0-4.5-4.5M12 15l4.5-4.5M5 19h14"/>',
    "arrow": '<path d="M5 12h14m-5-5 5 5-5 5"/>',
    "github": '<path d="M9 19c-4 1.3-4-2-5.5-2.5M14.5 21v-3.4a3 3 0 0 0-.8-2.3c2.7-.3 5.5-1.3 5.5-6a4.6 4.6 0 0 0-1.3-3.2 4.3 4.3 0 0 0-.1-3.2s-1-.3-3.4 1.3a11.6 11.6 0 0 0-6.2 0C5.8 2.6 4.8 2.9 4.8 2.9a4.3 4.3 0 0 0-.1 3.2 4.6 4.6 0 0 0-1.3 3.2c0 4.6 2.8 5.7 5.5 6a3 3 0 0 0-.8 2.3V21"/>',
    "check": '<path d="M20 6 9 17l-5-5"/>',
    "sun": '<circle cx="12" cy="12" r="4"/><path d="M12 2v2m0 16v2M4.9 4.9l1.4 1.4m11.4 11.4 1.4 1.4M2 12h2m16 0h2M4.9 19.1l1.4-1.4M17.7 6.3l1.4-1.4"/>',
    "moon": '<path d="M20 14.5A8 8 0 0 1 9.5 4a8 8 0 1 0 10.5 10.5Z"/>',
    "system": '<rect x="3" y="4" width="18" height="12" rx="2"/><path d="M8 20h8m-4-4v4"/>',
    "globe": '<circle cx="12" cy="12" r="9"/><path d="M3 12h18M12 3a14 14 0 0 1 0 18M12 3a14 14 0 0 0 0 18"/>',
    "terminal": '<rect x="3" y="4" width="18" height="16" rx="2.5"/><path d="m7 9 3 3-3 3m5 0h5"/>',
    "folder": '<path d="M3 7.5A2.5 2.5 0 0 1 5.5 5H9l2 2.5h7.5A2.5 2.5 0 0 1 21 10v7.5a2.5 2.5 0 0 1-2.5 2.5h-13A2.5 2.5 0 0 1 3 17.5Z"/><path d="M12 11v5m0 0-2-2m2 2 2-2"/>',
    "desktop": '<rect x="2.5" y="4" width="19" height="13" rx="2"/><path d="M8 21h8m-4-4v4M7 13l3-3 2 2 4-4"/>',
    "key": '<circle cx="8" cy="15" r="4"/><path d="m11 12 9-9m-3 3 2 2m-5 1 2 2"/>',
    "shield": '<path d="M12 3 4.5 6v5.5c0 4.6 3.2 8.4 7.5 9.5 4.3-1.1 7.5-4.9 7.5-9.5V6Z"/><path d="m9 12 2 2 4-4"/>',
    "import": '<path d="M4 15v3a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2v-3M12 4v11m0 0-4-4m4 4 4-4"/>',
    "layout": '<rect x="3" y="4" width="18" height="16" rx="2"/><path d="M9 4v16m6-16v16"/>',
    "plus": '<rect x="3" y="4" width="18" height="16" rx="2"/><path d="M12 9v6m-3-3h6"/>',
    "info": '<circle cx="12" cy="12" r="9"/><path d="M12 11v5m0-8h.01"/>',
    "refresh": '<path d="M20 11a8 8 0 0 0-14.6-4.5L4 8m0-4v4h4m-4 5a8 8 0 0 0 14.6 4.5L20 16m0 4v-4h-4"/>',
    "lock": '<rect x="5" y="11" width="14" height="9" rx="2"/><path d="M8 11V8a4 4 0 0 1 8 0v3"/>',
    "clock": '<circle cx="12" cy="12" r="9"/><path d="M12 7v5l3 2"/>',
    "bolt": '<path d="M13 3 5 14h6l-1 7 8-11h-6Z"/>',
    "sparkles": '<path d="M10 3.5 11.6 8a2 2 0 0 0 1.2 1.2l4.5 1.6-4.5 1.6a2 2 0 0 0-1.2 1.2L10 18.1l-1.6-4.5a2 2 0 0 0-1.2-1.2L2.7 10.8l4.5-1.6A2 2 0 0 0 8.4 8Z"/><path d="M18 3v4m-2-2h4M18 16v4m-2-2h4"/>',
}


def asset_hash(name):
    return hashlib.sha256((PUBLIC / name).read_bytes()).hexdigest()[:10]


def version_assets(html_text):
    """Add a content hash only to relative page asset URLs, leaving absolute og:image/JSON-LD URLs stable."""
    return re.sub(
        r'(?<=["\'])/(assets/[\w.-]+\.(?:png|gif|jpg|svg|webp|mp4))',
        lambda m: f"/{m[1]}?v={asset_hash(m[1])}",
        html_text,
    )


def icon(name, cls=""):
    attr = f' class="{cls}"' if cls else ""
    return (f'<svg{attr} viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" '
            f'stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">{ICON[name]}</svg>')


PROTOCOLS = ["SSH", "SFTP", "SCP", "FTP", "FTPS", "RDP", "VNC", "macOS Screen Sharing", "Serial", "Telnet",
             "Mosh", "Docker", "Kubernetes", "AWS Systems Manager", "SOCKS", "X11"]

# A small moving picture for each feature card; decoration only, so it is hidden from assistive technology.
VIZ = {
    "terminal": '<div class="v-term">' + "".join(
        f'<div class="pane"><u>{h}</u><em style="--n:{n}">{c}</em><em style="--n:{n2}" class="two">{c2}</em></div>'
        for h, c, n, c2, n2 in (("web-01", "$ systemctl restart nginx", 25, "active (running)", 16),
                                ("web-02", "$ systemctl restart nginx", 25, "active (running)", 16),
                                ("web-03", "$ systemctl restart nginx", 25, "active (running)", 16))) + "</div>",
    "folder": '<div class="v-files">' + "".join(
        f'<div style="--i:{i}"><b>{n}</b><s><i></i></s></div>' for i, n in enumerate(("backup.tar.gz", "app.log", "nginx.conf", "photo.heic"))) + "</div>",
    "desktop": '<div class="v-desk"><div class="bar"><u>build-box</u></div><div class="scr"><span class="win a"></span><span class="win b"></span>'
               '<svg class="ptr" viewBox="0 0 16 20"><path d="M1 1v15l4-3.6 2.600 6 2.700-1.200-2.600-5.800H14z"/></svg></div></div>',
    "key": '<div class="v-key"><svg viewBox="0 0 100 100">' + "".join(
        f'<path style="--i:{i}" pathLength="1" d="{d}"/>' for i, d in enumerate((
            "M22 62c2-9 1-14 3-21C30 24 43 16 57 18c15 2 24 15 24 30 0 9-1 17-3 24", "M33 72c4-10 3-18 4-26 1-9 8-15 16-14 8 1 13 8 13 16 0 12-2 22-5 31",
            "M45 80c4-11 5-20 5-31 0-3 5-3 5 0 0 13-1 24-4 34", "M29 27c8-9 18-13 29-11 8 1 15 5 20 11", "M18 48c1-4 1-8 3-12"))) + "</svg><span></span></div>",
    "shield": '<div class="v-shield"><code><mark>PROD</mark>rm -rf /srv/app</code><div class="ask"><span class="no"></span><span class="yes"></span></div></div>',
    "import": '<div class="v-import"><div class="src">' + "".join(f"<span style='--i:{i}'>{n}</span>" for i, n in enumerate(("Xshell", "MobaXterm", "PuTTY", "OpenSSH", "CSV")))
              + '</div><div class="flow"><i></i><i></i><i></i></div><div class="tree">' + "".join(
                  f'<div style="--i:{i}" class="{c}">{n}</div>' for i, (n, c) in enumerate((("Production", "f"), ("api-1", ""), ("db-primary", ""), ("Staging", "f"), ("web-01", "")))) + "</div></div>",
}

TERMINAL = [
    ("gloamux sessions add api-1 ssh api-1.example.com deploy 22 Production",
     '{"id":"5E003672-FF8F-4C5C-92C5-88414F3857EC"}'),
    ("gloamux sessions env Production production",
     '{"environment":"production","id":"E7FFEE7B-5F8C-453D-9923-5848358AD01C"}'),
    ("gloamux sessions list | jq -r '.[].name'",
     "Production\nStaging\napi-1\ndb-primary\nweb-staging\nWindows build box"),
    ("gloamux ssh api-1", "deploy@api-1:~$"),
]

PAGES = {
    "en": {
        "path": "/", "file": "index.html", "lang": "en", "hreflang": "en", "og_locale": "en_US",
        "title": "Gloamux: SSH, SFTP & Remote Desktop Client for Mac (Free)",
        "description": "Gloamux is a free native Mac app for SSH, SFTP, and RDP or VNC remote desktops. Saved connections, split terminals, and a file sidebar: an Xshell and MobaXterm alternative for Apple silicon.",
        "skip": "Skip to content",
        "nav_label": "Main", "nav": [("features", "Features"), ("tour", "Tour"), ("cli", "Command line"), ("guides", "Guides"), ("install", "Install"), ("faq", "FAQ")],
        "lang_switch": ("/zh-tw/", "zh-tw", "zh-Hant", "中文", "繁體中文"),
        "theme_label": "Appearance", "theme": {"system": "Match system", "light": "Light", "dark": "Dark"},
        "badge_tag": "What's new", "badge": "Release notes",
        "h1": 'Gloamux: SSH, SFTP &amp; RDP. <span class="accent-line">One native Mac app.</span>',
        "lede": "Saved connections, split terminals, server files, and remote desktops in one window.",
        "download": "Download for Mac", "github": "View on GitHub",
        "meta": ["Free", "macOS 14 or later", "Apple silicon", "No account"],
        "hero_alt": "Gloamux with a session tree of Lab, Production, and Staging folders, two terminals split side by side, and the workspace theme gallery",
        "chips": [("folder", "Files follow the focused pane"), ("desktop", "RDP through an SSH tunnel"), ("shield", "No account, no telemetry")],
        "marquee": "One workspace for every connection",
        "features_h2": "Built for looking after servers",
        "cards": [
            ("terminal", "Terminals that fit the work", "Split panes, and one command typed into all of them."),
            ("folder", "Files next to the shell", "A file sidebar that follows the focused pane."),
            ("desktop", "Remote desktops in a tab", "RDP and VNC, through an SSH tunnel if you like."),
            ("key", "Sign in once", "Passwords stay on this Mac, behind the Secure Enclave."),
            ("shield", "Guard rails for production", "Risky commands wait for a yes on production."),
            ("import", "Bring your sessions", "Import from Xshell, MobaXterm, PuTTY, OpenSSH, and CSV."),
        ], "tour_h2": "A closer look",
        "tour_label": "Gloamux screens",
        "tour": [
            ("layout", "Workspace", "Folders on the left, terminals side by side.",
             "/assets/gloamux-workspace.png", "Gloamux workspace with two split terminals and the theme gallery"),
            ("plus", "New connection", "Local, SSH, RDP, VNC, and more.",
             "/assets/gloamux-new-connection.png", "The New connection tab with the RDP section open, showing resolution, Retina, connection quality, and clipboard options"),
            ("bolt", "In action", "Split, retheme, and copy files.",
             "/assets/gloamux-workspace.gif", "Typing in one terminal, splitting a second server beside it, changing the theme, downloading files, and opening the Session Log"),
            ("clock", "Session Log", "Every command and file, kept per connection.",
             "/assets/gloamux-session-log.png", "Session Log with a connection's jump host, port forwarding, commands, and files in order"),
            ("sparkles", "AI agents", "Agents run only what you approve.",
             "/assets/gloamux-agents.gif", "An agent's read-only grep runs on its own, then a gzip command waits in a review sheet with the agent, session, destination, and reason until Run is clicked"),
        ], "facts_h2": "Gloamux at a glance",
        "facts": [
            ("What it is", "A native macOS SSH client, SFTP client, and remote desktop app"),
            ("Requirements", "macOS 14 or later on an Apple silicon Mac (M1 or newer)"),
            ("Protocols", "SSH, SFTP, SCP, FTP, FTPS, RDP, VNC, serial, Telnet, and Mosh"),
            ("Also opens", "Docker containers, Kubernetes pods, and AWS Systems Manager sessions"),
            ("Price", "Free, with no account"),
            ("Languages", "English, Traditional Chinese, Simplified Chinese, Japanese, and Spanish"),
            ("Built with", "Swift, SwiftUI, and AppKit, with a Rust remote desktop engine"),
        ],
        "guide": ("Read the user guide", REPO + "/blob/main/docs/en/USER-GUIDE.md"), "cli_h2": "Script it, or let an AI agent help",
        "cli_points": [
            ("Sessions, files, and tabs.", "Drive the app from the shell."),
            ("AI agents with review.", "gloamux mcp runs what you approve. No keys leave."),
            ("Automation built in.", "Runbooks, triggers, Shortcuts, and links."),
        ],
        "term_title": "Demo terminal", "replay": "Replay", "prompt": "Try help or theme amber",
        "palette": "73 color themes in the app. Try one on this page.",
        "term_comments": ["Save a server in a folder", "Tag the folder as production", "List what is saved", "Open the shell"], "trust_h2": "Your servers stay on your Mac",
        "trust": [
            ("No account", "Nothing to sign up for."),
            ("No telemetry", "It talks only to your servers."),
            ("Secure Enclave", "Passwords sealed by a hardware key."),
            ("Signed updates", "Each update is verified first."),
        ], "install_h2": "Up and running in a minute",
        "steps": [
            ("Download", "Get Gloamux.dmg."),
            ("Drag to Applications", "Drop Gloamux.app on Applications."),
            ("Open Gloamux", "Choose File › New connection."),
        ],
        "notes": [
            ("info", "First launch", "If macOS blocks it, choose <b>System Settings › Privacy &amp; Security › Open Anyway</b>."),
        ], "faq_h2": "Frequently asked questions",
        "faq": [
            ("What is Gloamux?", "Gloamux is a free, native macOS app for SSH, SFTP, and remote desktops. It keeps saved connections in folders, opens terminals side by side, shows the server's files next to the shell, and opens Windows or Mac desktops over RDP or VNC in a tab. It runs on Apple silicon Macs with macOS 14 or later."),
            ("Is Gloamux an Xshell or MobaXterm alternative for Mac?", "Yes, for SSH, file transfer, and remote desktop work. Gloamux rebuilds the workflows of tools such as Xshell and MobaXterm as a native Mac app, and imports sessions from Xshell, MobaXterm, PuTTY or KiTTY, OpenSSH, and CSV. It does not copy Windows-only features, so check that the ones you rely on are listed."),
            ("Which Macs does Gloamux support?", "Gloamux needs macOS 14 or later on an Apple silicon Mac (M1 or newer). Intel Macs are not supported."),
            ("Is Gloamux free?", "Yes. Gloamux.dmg is a free download from GitHub Releases, the source code is on GitHub, and there is no account to create. The free edition includes the features described here; ongoing maintenance focuses on fixes."),
            ("Can Gloamux transfer files over SFTP?", "Yes. A file sidebar follows the focused terminal, and a two-pane transfer view has a resumable queue. Gloamux supports SFTP, SCP, FTP, and FTPS, with Quick Look and editing remote files in Mac apps."),
            ("Can I open a Windows remote desktop from a Mac with Gloamux?", "Yes. Gloamux supports RDP with Network Level Authentication, and VNC including macOS Screen Sharing, in a tab. A remote desktop can go through an SSH tunnel and share the clipboard."),
            ("Does Gloamux collect my data or passwords?", "No. Gloamux needs no account and sends no analytics or telemetry. Connections are stored on your Mac, and saved passwords are sealed with a Secure Enclave key or kept in an optional master-password vault. Besides the connections you open, it only checks whether saved hosts are reachable and checks for updates once a day, and you can turn both off in Settings."),
            ("How do I install and update Gloamux?", "Download Gloamux.dmg, open it, and drag Gloamux.app onto Applications. The app is ad hoc signed and not notarized, so the first time macOS may ask you to allow it in System Settings › Privacy & Security › Open Anyway. Use Gloamux › Check for Updates for signed in-app updates."),
            ("Does Gloamux have a command line?", "Yes. The gloamux command line covers sessions, files, tabs, forwarding, runbooks, and settings."),
            ("Can AI agents such as Claude Code use Gloamux?", "Yes, through gloamux mcp, a local Model Context Protocol server. You turn it on in Settings › Agents and choose the sessions an agent may use. Its commands wait for your review in Gloamux, plain read-only commands can run on their own in a session you allow (never in production), and every request is kept in an activity list. Agents never receive passwords or keys."),
            ("Where do I report a problem?", "Open an issue on GitHub with your macOS version, Mac model, and the steps that reproduce it. You can also use Help › Report Problem in the app."),
        ],
        "cta_h2": "Bring every server into one window",
        "cta_p": "Free download for macOS 14 or later on Apple silicon.",
        "releases": "Release notes",
        "footer_links": [("GitHub", REPO), ("Release notes", REPO + "/releases"), ("User guide", REPO + "/blob/main/docs/en/USER-GUIDE.md"), ("Report an issue", REPO + "/issues"), ("OpenLaunchPad", "https://openlaunchpad.gloamkit.net/")],
        "app_description": "Gloamux is a native macOS workspace for SSH, file transfer, and remote desktops: saved connections in folders, split terminals, an SFTP file sidebar, and RDP or VNC desktops in a tab.",
        "feature_list": [
            "Saved SSH, SFTP, RDP, and VNC connections organized in folders",
            "Split terminals with broadcast input and 73 color themes",
            "SFTP, SCP, FTP, and FTPS file sidebar and resumable transfer queue",
            "Windows RDP (NLA) and VNC remote desktops over SSH tunnels",
            "Secure Enclave password sealing and optional master-password vault",
            "Local MCP server (gloamux mcp) with command review for AI agents",
            "Session import from Xshell, MobaXterm, PuTTY, OpenSSH, and CSV",
            "Full gloamux command-line interface and Markdown runbooks",
        ],
        "guides_h2": "Guides & technical references",
        "guides_lede": "Step-by-step setup guides for migrating sessions, connecting AI agents safely over MCP, tunneling RDP/VNC, scripting the CLI, and reviewing how Gloamux protects credentials.",
        "read_guide": "Read guide",
        "home_label": "Gloamux",
        "guides_label": "Guides",
        "related_h2": "Related guides",
        "updated_label": "Updated",
        "category": "SSH client",
    },
    "zh": {
        "path": "/zh-tw/", "file": "zh-tw/index.html", "lang": "zh-Hant", "hreflang": "zh-Hant", "og_locale": "zh_TW",
        "title": "Gloamux：Mac 免費 SSH、SFTP 與 RDP 遠端桌面工具",
        "description": "Gloamux 是 Apple silicon Mac 的免費原生 SSH 用戶端，整合 SFTP 檔案傳輸、RDP／VNC 遠端桌面、分割終端機與連線管理，是 Mac 上的 Xshell、MobaXterm 替代方案。無帳號、無遙測。",
        "skip": "跳到主要內容",
        "nav_label": "主要導覽", "nav": [("features", "功能"), ("tour", "介面"), ("cli", "命令列"), ("guides", "指南"), ("install", "安裝"), ("faq", "常見問題")],
        "lang_switch": ("/", "en", "en", "EN", "English"),
        "theme_label": "外觀", "theme": {"system": "跟隨系統", "light": "淺色", "dark": "深色"},
        "badge_tag": "新功能", "badge": "看版本說明",
        "h1": 'Gloamux：SSH、SFTP 與 RDP<span class="accent-line">一個原生 Mac App</span>',
        "lede": "連線、分割終端機、伺服器檔案和遠端桌面，都在同一個視窗。",
        "download": "下載 Mac 版", "github": "在 GitHub 查看",
        "meta": ["免費", "macOS 14 以上", "Apple silicon", "不需帳號"],
        "hero_alt": "Gloamux 工作區，左側是 Lab、Production、Staging 連線資料夾，中間兩個並排終端機，右側是配色主題",
        "chips": [("folder", "檔案側欄跟著焦點窗格"), ("desktop", "RDP 走 SSH 通道"), ("shield", "無帳號、無遙測")],
        "marquee": "所有連線，一個工作區",
        "features_h2": "為管理伺服器而做",
        "cards": [
            ("terminal", "配合工作方式的終端機", "分割窗格，一個指令同時打進每一格。"),
            ("folder", "檔案就在 shell 旁邊", "檔案側欄跟著目前的窗格切換。"),
            ("desktop", "遠端桌面開在分頁裡", "RDP 與 VNC，也能走 SSH 通道。"),
            ("key", "登入一次就好", "密碼留在這台 Mac，由 Secure Enclave 保護。"),
            ("shield", "正式環境的防護", "正式環境的危險指令，先確認才執行。"),
            ("import", "帶著原本的連線過來", "從 Xshell、MobaXterm、PuTTY、OpenSSH 與 CSV 匯入。"),
        ], "tour_h2": "仔細看看",
        "tour_label": "Gloamux 畫面",
        "tour": [
            ("layout", "工作區", "左側是資料夾，終端機並排。",
             "/assets/gloamux-workspace.png", "Gloamux 工作區，兩個並排終端機與配色主題"),
            ("plus", "新連線", "本機、SSH、RDP、VNC 等連線。",
             "/assets/gloamux-new-connection.png", "新連線分頁，展開 RDP 區段，顯示解析度、Retina、連線品質與剪貼簿選項"),
            ("bolt", "實際操作", "並排、換主題、搬檔案。",
             "/assets/gloamux-workspace.gif", "在終端機輸入指令、並排第二台伺服器、切換主題、下載檔案並打開連線歷史"),
            ("clock", "連線歷史", "每次連線的指令與檔案都有紀錄。",
             "/assets/gloamux-session-log.png", "連線歷史依序顯示一次連線的跳板、連接埠轉送、指令與檔案"),
            ("sparkles", "AI 代理", "代理只執行你核准的指令。",
             "/assets/gloamux-agents.gif", "代理的唯讀 grep 自動執行；接著 gzip 指令在審核視窗中顯示代理、連線、目的地與原因，等待按下執行"),
        ], "facts_h2": "Gloamux 軟體資訊",
        "facts": [
            ("軟體類型", "原生 macOS SSH 用戶端、SFTP 檔案傳輸與遠端桌面工具"),
            ("系統需求", "macOS 14 以上，Apple silicon Mac（M1 或更新）"),
            ("支援協定", "SSH、SFTP、SCP、FTP、FTPS、RDP、VNC、Serial、Telnet 與 Mosh"),
            ("其他連線", "Docker 容器、Kubernetes pod 與 AWS Systems Manager 工作階段"),
            ("價格", "免費，不需要帳號"),
            ("介面語言", "英文、繁體中文、簡體中文、日文與西班牙文"),
            ("開發技術", "Swift、SwiftUI、AppKit，以及 Rust 遠端桌面引擎"),
        ],
        "guide": ("閱讀完整使用說明", REPO + "/blob/main/docs/zh-TW/USER-GUIDE.md"), "cli_h2": "寫成腳本，或讓 AI 代理幫忙",
        "cli_points": [
            ("連線、檔案與分頁。", "從 shell 操作整個 App。"),
            ("由你審核的 AI 代理。", "gloamux mcp 只執行你核准的指令，金鑰不外流。"),
            ("內建自動化。", "執行手冊、觸發、捷徑與連結。"),
        ],
        "term_title": "示範終端機", "replay": "重播", "prompt": "試試 help 或 theme amber",
        "palette": "App 內有 73 組配色，挑一組套在這個網站上看看",
        "term_comments": ["把伺服器存進資料夾", "把資料夾標成正式環境", "列出已儲存的連線", "開啟 shell"], "trust_h2": "你的伺服器資料留在你的 Mac",
        "trust": [
            ("不需帳號", "不必註冊。"),
            ("沒有遙測", "只連到你的伺服器。"),
            ("Secure Enclave", "密碼由硬體金鑰保護。"),
            ("簽章更新", "每次更新都先驗證。"),
        ], "install_h2": "一分鐘就能開始用",
        "steps": [
            ("下載", "取得 Gloamux.dmg。"),
            ("拖進應用程式", "把 Gloamux.app 拖到「應用程式」。"),
            ("打開 Gloamux", "選「檔案 › 新連線」。"),
        ],
        "notes": [
            ("info", "第一次打開", "若被 macOS 擋下，請到<b>系統設定 › 隱私權與安全性 › 強制打開</b>。"),
        ], "faq_h2": "Gloamux 常見問題",
        "faq": [
            ("Gloamux 是什麼？", "Gloamux 是免費的原生 macOS SSH、SFTP 與遠端桌面工具。它把連線收在資料夾、讓終端機並排、把伺服器檔案放在 shell 旁邊，並在分頁中以 RDP 或 VNC 開啟 Windows 或 Mac 桌面。支援 macOS 14 以上的 Apple silicon Mac。"),
            ("Gloamux 可以當 Mac 版的 Xshell 或 MobaXterm 嗎？", "在 SSH、檔案傳輸與遠端桌面這些工作上可以。Gloamux 參考 Xshell、MobaXterm 等工具的工作方式，重新打造成原生 Mac App，並可匯入 Xshell、MobaXterm、PuTTY 或 KiTTY、OpenSSH 與 CSV 連線。它沒有照搬 Windows 專屬功能，請先確認你常用的功能在清單上。"),
            ("Gloamux 支援哪些 Mac？", "需要 macOS 14 以上，以及 Apple silicon Mac（M1 或更新）。目前不支援 Intel Mac。"),
            ("Gloamux 是免費的嗎？", "是。可以從 GitHub Releases 免費下載 Gloamux.dmg，原始碼公開在 GitHub，也不需要註冊帳號。免費版已包含這裡介紹的功能，後續維護以問題修正為主。"),
            ("Gloamux 可以用 SFTP 傳檔嗎？", "可以。檔案側欄會跟著目前的終端機，雙欄傳輸介面有可續傳的佇列。支援 SFTP、SCP、FTP 與 FTPS，也能快速查看，或用 Mac App 編輯遠端檔案。"),
            ("可以從 Mac 用 Gloamux 連 Windows 遠端桌面嗎？", "可以。Gloamux 支援具 Network Level Authentication 的 RDP，以及 VNC 和 macOS 螢幕共享，都開在分頁裡。遠端桌面可以走 SSH 通道，也能共用剪貼簿。"),
            ("Gloamux 會收集我的資料或密碼嗎？", "不會。Gloamux 不需要帳號，也不傳送分析或遙測資料。連線設定存在你的 Mac，儲存的密碼以 Secure Enclave 金鑰或選用的主密碼保管庫保護。除了你開啟的連線，它只會檢查已存主機能否連線，以及每天檢查一次更新，兩者都能在設定中關閉。"),
            ("如何安裝和更新 Gloamux？", "下載 Gloamux.dmg，打開後把 Gloamux.app 拖到「應用程式」。App 是 ad hoc 簽署、尚未經 Apple 公證，第一次打開時可能要到「系統設定 › 隱私權與安全性」按「強制打開」。可用「Gloamux › 檢查更新」安裝通過簽章驗證的更新。"),
            ("Gloamux 有命令列嗎？", "有。gloamux 命令列涵蓋連線、檔案、分頁、轉送、執行手冊與設定。"),
            ("Claude Code 等 AI 代理可以使用 Gloamux 嗎？", "可以，透過本機的 Model Context Protocol 伺服器 gloamux mcp。在「設定 › AI 代理」開啟，並選擇代理可以使用的連線。代理的指令會等你在 Gloamux 裡審核；你允許的連線可以讓單純的唯讀指令自動執行（正式環境除外），每個請求都會留在活動紀錄裡。代理拿不到密碼或金鑰。"),
            ("遇到問題要到哪裡回報？", "請到 GitHub Issues 開一則問題，附上 macOS 版本、Mac 型號與重現步驟。也能在 App 裡用「說明 › 回報問題」回報。"),
        ],
        "cta_h2": "把所有伺服器收進同一個視窗",
        "cta_p": "免費下載，支援 macOS 14 以上的 Apple silicon Mac。",
        "releases": "版本說明",
        "footer_links": [("GitHub", REPO), ("版本說明", REPO + "/releases"), ("使用說明", REPO + "/blob/main/docs/zh-TW/USER-GUIDE.md"), ("回報問題", REPO + "/issues"), ("OpenLaunchPad", "https://openlaunchpad.gloamkit.net/")],
        "app_description": "Gloamux 是原生 macOS 遠端連線工作區：連線收在資料夾、分割終端機、SFTP 檔案側欄，以及開在分頁裡的 RDP 或 VNC 遠端桌面。",
        "feature_list": [
            "以資料夾管理已儲存的 SSH、SFTP、RDP 與 VNC 連線",
            "支援分割窗格、同步輸入與 73 組配色主題的原生終端機",
            "SFTP、SCP、FTP 與 FTPS 檔案側欄及可續傳傳輸佇列",
            "透過 SSH 通道在分頁中開啟 Windows RDP（NLA）與 VNC 遠端桌面",
            "Secure Enclave 密碼封存與選用主密碼保管庫",
            "內建本機 MCP 伺服器（gloamux mcp），逐條審核 AI 代理指令",
            "支援從 Xshell、MobaXterm、PuTTY、OpenSSH 與 CSV 匯入連線",
            "完整 gloamux 命令列工具與 Markdown 執行手冊",
        ],
        "guides_h2": "深入指南與技術文件",
        "guides_lede": "完整說明如何從 Xshell／MobaXterm 遷移連線、透過 MCP 讓 AI 代理安全連主機、RDP／VNC 走 SSH 通道、命令列速查與安全架構。",
        "read_guide": "閱讀指南",
        "home_label": "Gloamux",
        "guides_label": "指南",
        "related_h2": "相關指南",
        "updated_label": "最後更新",
        "category": "SSH 用戶端",
    },
}

E = html.escape


def safe_json_ld(data):
    return json.dumps(data, ensure_ascii=False, indent=1).replace("</", "<\\/")


def guide_path(key, slug):
    prefix = "/zh-tw/" if key == "zh" else "/"
    return f"{prefix}{slug}/"


def guide_file(key, slug):
    prefix = "zh-tw/" if key == "zh" else ""
    return f"{prefix}{slug}/index.html"


def render_guide_cards(key, items):
    t = PAGES[key]
    out = []
    for g in items:
        gd = g[key]
        href = guide_path(key, g["slug"])
        out.append(
            f'<a class="guide-card" href="{href}">'
            f'<h3>{icon(g["icon"])}{E(gd["nav_title"])}</h3>'
            f'<p>{E(gd["card_summary"])}</p>'
            f'<span class="read-more">{E(t["read_guide"])}{icon("arrow")}</span>'
            f'</a>'
        )
    return "".join(out)


def guide_json_ld(key, guide):
    t = PAGES[key]
    gd = guide[key]
    other_key = "zh" if key == "en" else "en"
    url = SITE + guide_path(key, guide["slug"])
    other_url = SITE + guide_path(other_key, guide["slug"])
    home_url = SITE + t["path"]
    graph = [
        {"@type": "WebSite", "@id": SITE + "/#website", "name": "Gloamux", "url": SITE + "/", "inLanguage": ["en", "zh-Hant"]},
        {
            "@type": "WebPage",
            "@id": url + "#webpage",
            "url": url,
            "name": gd["title"],
            "description": gd["description"],
            "inLanguage": t["lang"],
            "isPartOf": {"@id": SITE + "/#website"},
            "about": {"@id": SITE + "/#app"},
            "datePublished": MODIFIED,
            "dateModified": MODIFIED,
            "workTranslation" if key == "en" else "translationOfWork": {"@id": other_url + "#webpage"},
        },
        {
            "@type": "TechArticle",
            "@id": url + "#article",
            "headline": gd["h1"],
            "description": gd["description"],
            "inLanguage": t["lang"],
            "mainEntityOfPage": {"@id": url + "#webpage"},
            "about": {"@id": SITE + "/#app"},
            "author": {"@type": "Person", "name": "LuckyFishOno", "url": "https://github.com/LuckyFishOno"},
            "datePublished": MODIFIED,
            "dateModified": MODIFIED,
            "image": SITE + "/assets/gloamux-workspace.png",
        },
        {
            "@type": "BreadcrumbList",
            "@id": url + "#breadcrumb",
            "itemListElement": [
                {"@type": "ListItem", "position": 1, "name": t["home_label"], "item": home_url},
                {"@type": "ListItem", "position": 2, "name": t["guides_label"], "item": home_url + "#guides"},
                {"@type": "ListItem", "position": 3, "name": gd["nav_title"], "item": url},
            ],
        },
    ]
    return safe_json_ld({"@context": "https://schema.org", "@graph": graph})


def render_section(sec):
    parts = [f"<h2>{E(sec['h2'])}</h2>"]
    for para in sec.get("p", []):
        parts.append(f"<p>{para}</p>")
    if "ul" in sec:
        items = "".join(f"<li>{item}</li>" for item in sec["ul"])
        parts.append(f"<ul>{items}</ul>")
    if "ol" in sec:
        items = "".join(f"<li>{item}</li>" for item in sec["ol"])
        parts.append(f"<ol>{items}</ol>")
    if "table" in sec:
        tbl = sec["table"]
        ths = "".join(f"<th>{E(h)}</th>" for h in tbl["headers"])
        trs = "".join(
            "<tr>" + "".join(f"<td>{E(c)}</td>" for c in row) + "</tr>"
            for row in tbl["rows"]
        )
        parts.append(f'<div class="table-scroll"><table><thead><tr>{ths}</tr></thead><tbody>{trs}</tbody></table></div>')
    if "code" in sec:
        parts.append(f"<pre><code>{E(sec['code'])}</code></pre>")
    if "callout" in sec:
        parts.append(f'<div class="callout"><p>{E(sec["callout"])}</p></div>')
    return "<section>" + "".join(parts) + "</section>"


def guide_page(key, guide):
    t = PAGES[key]
    gd = guide[key]
    other_key = "zh" if key == "en" else "en"
    other = PAGES[other_key]
    url = SITE + guide_path(key, guide["slug"])
    en_url = SITE + guide_path("en", guide["slug"])
    zh_url = SITE + guide_path("zh", guide["slug"])
    alt_href = guide_path(other_key, guide["slug"])
    _, alt_code, alt_hreflang, alt_short, alt_long = t["lang_switch"]
    alternates = (
        f'<link rel="alternate" hreflang="en" href="{en_url}">'
        f'<link rel="alternate" hreflang="zh-Hant" href="{zh_url}">'
        f'<link rel="alternate" hreflang="x-default" href="{en_url}">'
    )
    nav = "".join(f'<a href="{t["path"]}#{i}">{E(l)}</a>' for i, l in t["nav"])
    theme = "".join(
        f'<button type="button" role="radio" aria-checked="false" data-theme-value="{v}" aria-label="{E(t["theme"][v])}" title="{E(t["theme"][v])}">{icon(ic)}</button>'
        for v, ic in (("system", "system"), ("light", "sun"), ("dark", "moon"))
    )
    sections_html = "\n".join(render_section(sec) for sec in gd["sections"])
    by_slug = {g["slug"]: g for g in GUIDES}
    related_items = [by_slug[s] for s in guide["related"] if s in by_slug]
    related_html = render_guide_cards(key, related_items)
    footer_links = "".join(f'<a href="{u}">{E(l)}</a>' for l, u in t["footer_links"])

    return f"""<!doctype html>
<html lang="{t['lang']}">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
<title>{E(gd['title'])}</title>
<meta name="description" content="{E(gd['description'])}">
<meta name="robots" content="index, follow, max-image-preview:large, max-snippet:-1">
<meta name="theme-color" content="#f7f6fc">
<meta name="color-scheme" content="light dark">
<link rel="canonical" href="{url}">
{alternates}
<meta property="og:type" content="article">
<meta property="og:site_name" content="Gloamux">
<meta property="og:locale" content="{t['og_locale']}">
<meta property="og:locale:alternate" content="{other['og_locale']}">
<meta property="og:title" content="{E(gd['title'])}">
<meta property="og:description" content="{E(gd['description'])}">
<meta property="og:url" content="{url}">
<meta property="og:image" content="{SITE}/assets/gloamux-workspace.png">
<meta property="og:image:width" content="1320">
<meta property="og:image:height" content="840">
<meta property="og:image:alt" content="{E(t['hero_alt'])}">
<meta name="twitter:card" content="summary_large_image">
<meta name="twitter:title" content="{E(gd['title'])}">
<meta name="twitter:description" content="{E(gd['description'])}">
<meta name="twitter:image" content="{SITE}/assets/gloamux-workspace.png">
<link rel="icon" href="/favicon.ico" sizes="any">
<link rel="icon" type="image/png" sizes="32x32" href="/favicon-32.png">
<link rel="icon" type="image/png" sizes="16x16" href="/favicon-16.png">
<link rel="apple-touch-icon" sizes="180x180" href="/apple-touch-icon.png">
<script>{(PUBLIC.parent / 'scripts' / 'head.js').read_text(encoding='utf-8')}</script>
<link rel="stylesheet" href="/style.css?v={asset_hash('style.css')}">
<script src="/site.js?v={asset_hash('site.js')}" defer></script>
<script type="application/ld+json">
{guide_json_ld(key, guide)}
</script>
</head>
<body>
<a class="skip" href="#main">{E(t['skip'])}</a>
<div class="aurora" aria-hidden="true"><span></span><span></span><span></span></div>
<header class="site-header">
<div class="wrap nav">
<a class="brand" href="{t['path']}"><img src="/assets/icon-64.png" alt="" width="32" height="32">Gloamux</a>
<nav class="navlinks" aria-label="{E(t['nav_label'])}">{nav}</nav>
<div class="controls">
<a class="lang" href="{alt_href}" hreflang="{alt_hreflang}" lang="{alt_hreflang}" data-lang="{alt_code}">{icon('globe')}<span>{alt_short}</span></a>
<div class="theme-switch" role="radiogroup" aria-label="{E(t['theme_label'])}">{theme}</div>
</div>
</div>
</header>
<main id="main">
<article class="article-wrap">
<nav class="crumbs" aria-label="Breadcrumb">
<a href="{t['path']}">{E(t['home_label'])}</a><span aria-hidden="true">/</span><a href="{t['path']}#guides">{E(t['guides_label'])}</a><span aria-hidden="true">/</span><span aria-current="page">{E(gd['nav_title'])}</span>
</nav>
<header class="article-hero">
<h1>{E(gd['h1'])}</h1>
<p class="lede">{E(gd['lede'])}</p>
<div class="article-meta">
<span>{E(t['updated_label'])}: {MODIFIED}</span>
<span>macOS 14+ · Apple silicon</span>
</div>
</header>
<div class="article-body">
{sections_html}
</div>
<aside class="related-guides" aria-labelledby="related-title">
<h2 id="related-title">{E(t['related_h2'])}</h2>
<div class="related-list">{related_html}</div>
</aside>
</article>
<div class="wrap" style="margin-top:56px">
<div class="cta">
<img src="/assets/icon-176.png" alt="" width="88" height="88" loading="lazy">
<h2>{E(t['cta_h2'])}</h2>
<p>{E(t['cta_p'])}</p>
<div class="actions"><a class="button primary" href="{DMG}">{icon('download')}{E(t['download'])}</a><a class="button ghost" href="{t['path']}">{E(t['home_label'])}</a></div>
</div>
</div>
</main>
<footer class="site-footer">
<div class="wrap footer-grid">
<span>© 2026 luckyfishono. All rights reserved.</span>
<nav class="footer-links" aria-label="Gloamux">{footer_links}<a href="{alt_href}" hreflang="{alt_hreflang}" lang="{alt_hreflang}" data-lang="{alt_code}">{alt_long}</a></nav>
</div>
</footer>
</body>
</html>
"""


def json_ld(key, t):
    url = SITE + t["path"]
    other = PAGES["zh" if key == "en" else "en"]
    app = {
        "@type": "SoftwareApplication",
        "@id": SITE + "/#app",
        "name": "Gloamux",
        "url": url,
        "description": t["app_description"],
        "applicationCategory": "DeveloperApplication",
        "applicationSubCategory": t["category"],
        "operatingSystem": "macOS 14 or later",
        "softwareRequirements": "Apple silicon Mac (M1 or newer)",
        "processorRequirements": "arm64",
        "datePublished": RELEASED,
        "downloadUrl": DMG,
        "installUrl": DMG,
        "releaseNotes": REPO + "/releases/latest",
        "image": SITE + "/assets/app-icon.png",
        "screenshot": [SITE + "/assets/gloamux-workspace.png", SITE + "/assets/gloamux-new-connection.png"],
        "featureList": t["feature_list"],
        "inLanguage": ["en", "zh-Hant", "zh-Hans", "ja", "es"],
        "isAccessibleForFree": True,
        "offers": {"@type": "Offer", "price": "0", "priceCurrency": "USD", "url": REPO + "/releases/latest"},
        "author": {"@type": "Person", "name": "LuckyFishOno", "url": "https://github.com/LuckyFishOno"},
        "sameAs": [REPO],
    }
    graph = [
        {"@type": "WebSite", "@id": SITE + "/#website", "name": "Gloamux", "url": SITE + "/", "inLanguage": ["en", "zh-Hant"]},
        {"@type": "WebPage", "@id": url + "#webpage", "url": url, "name": t["title"], "description": t["description"],
         "inLanguage": t["lang"], "isPartOf": {"@id": SITE + "/#website"}, "about": {"@id": SITE + "/#app"},
         "primaryImageOfPage": SITE + "/assets/gloamux-workspace.png", "dateModified": MODIFIED,
         "workTranslation" if key == "en" else "translationOfWork": {"@id": SITE + other["path"] + "#webpage"}},
        app,
        {"@type": "FAQPage", "@id": url + "#faq", "inLanguage": t["lang"], "isPartOf": {"@id": url + "#webpage"},
         "mainEntity": [{"@type": "Question", "name": q, "acceptedAnswer": {"@type": "Answer", "text": a}} for q, a in t["faq"]]},
    ]
    return safe_json_ld({"@context": "https://schema.org", "@graph": graph})


def page(key):
    t = PAGES[key]
    url = SITE + t["path"]
    alt_href, alt_code, alt_hreflang, alt_short, alt_long = t["lang_switch"]
    alternates = "".join(f'<link rel="alternate" hreflang="{p["hreflang"]}" href="{SITE + p["path"]}">' for p in PAGES.values())
    alternates += f'<link rel="alternate" hreflang="x-default" href="{SITE}/">'
    nav = "".join(f'<a href="#{i}">{E(l)}</a>' for i, l in t["nav"])
    theme = "".join(
        f'<button type="button" role="radio" aria-checked="false" data-theme-value="{v}" aria-label="{E(t["theme"][v])}" title="{E(t["theme"][v])}">{icon(ic)}</button>'
        for v, ic in (("system", "system"), ("light", "sun"), ("dark", "moon")))
    meta = "".join(f'<span>{icon("check")}{E(m)}</span>' for m in t["meta"])
    chips = "".join(f'<div class="float-chip {c}"><i>{icon(ic)}</i>{E(text)}</div>' for c, (ic, text) in zip(("one", "two", "three"), t["chips"]))
    proto = "".join(f"<span>{E(p)}</span>" for p in PROTOCOLS)
    proto_dup = "".join(f'<span aria-hidden="true">{E(p)}</span>' for p in PROTOCOLS)
    cards = "".join(
        f'<article class="card c-{ic}" data-reveal style="--i:{i % 3}"><div class="viz" aria-hidden="true">{VIZ[ic]}</div><div class="say"><h3>{icon(ic)}{E(h)}</h3><p>{E(p)}</p></div></article>'
        for i, (ic, h, p) in enumerate(t["cards"]))
    tabs = "".join(
        f'<button class="tab" type="button" role="tab" id="tab-{i}" aria-controls="screen-{i}" aria-selected="{str(i == 0).lower()}" tabindex="{0 if i == 0 else -1}">'
        f'<h3>{icon(ic)}{E(h)}</h3><p>{E(p)}</p><span class="bar" aria-hidden="true"></span></button>'
        for i, (ic, h, p, _, _) in enumerate(t["tour"]))
    def screen(src, alt):
        if src.endswith(".gif"):
            # Someone who asks for reduced motion, or has no script, plays the recording when they want to.
            return (f'<video controls muted playsinline preload="metadata" poster="{src[:-4]}-poster.jpg" width="1000" height="636" aria-label="{E(alt)}">'
                    f'<source src="{src[:-4]}.mp4" type="video/mp4"></video>')
        return f'<img src="{src}" alt="{E(alt)}" width="1320" height="840" loading="lazy" decoding="async">'
    screens = "".join(
        f'<div class="window" role="tabpanel" id="screen-{i}" aria-labelledby="tab-{i}"{"" if i == 0 else " hidden"}>{screen(src, alt)}</div>'
        for i, (_, _, _, src, alt) in enumerate(t["tour"]))
    facts = "".join(f"<div><dt>{E(k)}</dt><dd>{E(v)}</dd></div>" for k, v in t["facts"])
    points = "".join(f'<li>{icon("check")}<span><b>{E(b)}</b> {E(p)}</span></li>' for b, p in t["cli_points"])
    term_steps = [{"comment": c, "cmd": cmd, "out": out} for c, (cmd, out) in zip(t["term_comments"], TERMINAL)]
    term_static = "\n".join(
        f'<span class="c"># {E(s["comment"])}</span>\n<span class="p">$</span> {E(s["cmd"])}\n<span class="o">{E(s["out"])}</span>' for s in term_steps)
    trust = "".join(f'<div data-reveal style="--i:{i}"><strong>{h}</strong><p>{E(p)}</p></div>' for i, (h, p) in enumerate(t["trust"]))
    steps = "".join(f'<li data-reveal style="--i:{i}"><h3>{E(h)}</h3><p>{E(p)}</p></li>' for i, (h, p) in enumerate(t["steps"]))
    notes = "".join(f'<div class="note" data-reveal>{icon(ic)}<div><h3>{E(h)}</h3><p>{p}</p></div></div>' for ic, h, p in t["notes"])
    faq = "".join(
        f'<details{" open" if i == 0 else ""}><summary>{E(q)}</summary><div class="answer"><p>{E(a)}</p></div></details>'
        for i, (q, a) in enumerate(t["faq"]))
    footer_links = "".join(f'<a href="{u}">{E(l)}</a>' for l, u in t["footer_links"])
    guide_label, guide_url = t["guide"]
    guide_cards = render_guide_cards(key, GUIDES)

    return f"""<!doctype html>
<html lang="{t['lang']}">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
<title>{E(t['title'])}</title>
<meta name="description" content="{E(t['description'])}">
<meta name="robots" content="index, follow, max-image-preview:large, max-snippet:-1">
<meta name="theme-color" content="#f7f6fc">
<meta name="color-scheme" content="light dark">
<link rel="canonical" href="{url}">
{alternates}
<meta property="og:type" content="website">
<meta property="og:site_name" content="Gloamux">
<meta property="og:locale" content="{t['og_locale']}">
<meta property="og:locale:alternate" content="{PAGES['zh' if key == 'en' else 'en']['og_locale']}">
<meta property="og:title" content="{E(t['title'])}">
<meta property="og:description" content="{E(t['description'])}">
<meta property="og:url" content="{url}">
<meta property="og:image" content="{SITE}/assets/gloamux-workspace.png">
<meta property="og:image:width" content="1320">
<meta property="og:image:height" content="840">
<meta property="og:image:alt" content="{E(t['hero_alt'])}">
<meta name="twitter:card" content="summary_large_image">
<meta name="twitter:title" content="{E(t['title'])}">
<meta name="twitter:description" content="{E(t['description'])}">
<meta name="twitter:image" content="{SITE}/assets/gloamux-workspace.png">
<link rel="icon" href="/favicon.ico" sizes="any">
<link rel="icon" type="image/png" sizes="32x32" href="/favicon-32.png">
<link rel="icon" type="image/png" sizes="16x16" href="/favicon-16.png">
<link rel="apple-touch-icon" sizes="180x180" href="/apple-touch-icon.png">
<link rel="preload" as="image" href="/assets/gloamux-workspace.png" fetchpriority="high">
<script>{(PUBLIC.parent / 'scripts' / 'head.js').read_text(encoding='utf-8')}</script>
<link rel="stylesheet" href="/style.css?v={asset_hash('style.css')}">
<script src="/motion.js?v={asset_hash('motion.js')}" defer></script>
<script src="/site.js?v={asset_hash('site.js')}" defer></script>
<script type="application/ld+json">
{json_ld(key, t)}
</script>
</head>
<body>
<a class="skip" href="#main">{E(t['skip'])}</a>
<div class="aurora" aria-hidden="true"><span></span><span></span><span></span></div>
<header class="site-header">
<div class="wrap nav">
<a class="brand" href="{t['path']}"><img src="/assets/icon-64.png" alt="" width="32" height="32">Gloamux</a>
<nav class="navlinks" aria-label="{E(t['nav_label'])}">{nav}</nav>
<div class="controls">
<a class="lang" href="{alt_href}" hreflang="{alt_hreflang}" lang="{alt_hreflang}" data-lang="{alt_code}">{icon('globe')}<span>{alt_short}</span></a>
<div class="theme-switch" role="radiogroup" aria-label="{E(t['theme_label'])}">{theme}</div>
</div>
</div>
</header>
<main id="main">
<div class="wrap hero">
<a class="badge" href="{REPO}/releases/latest" data-rise style="--i:0"><b>{E(t['badge_tag'])}</b>{E(t['badge'])}{icon('arrow')}</a>
<h1 data-rise style="--i:1">{t['h1']}</h1>
<p class="lede" data-rise style="--i:2">{E(t['lede'])}</p>
<div class="actions" data-rise style="--i:3">
<a class="button primary" href="{DMG}">{icon('download')}{E(t['download'])}</a>
<a class="button ghost" href="{REPO}">{icon('github')}{E(t['github'])}</a>
</div>
<div class="meta" data-rise style="--i:4">{meta}</div>
<div class="stage" data-rise style="--i:5">
<div class="window"><img src="/assets/gloamux-workspace.png" alt="{E(t['hero_alt'])}" width="1320" height="840" fetchpriority="high" decoding="async"></div>
{chips}
</div>
<div class="palette" data-palette-box hidden><p>{E(t['palette'])}</p><div class="palette-rail" role="group" aria-label="{E(t['palette'])}" data-palette-rail></div></div>
</div>

<div class="marquee" aria-label="{E(t['marquee'])}">
<p class="marquee-label">{E(t['marquee'])}</p>
<div class="marquee-track">{proto}{proto_dup}</div>
</div>

<section id="features" aria-labelledby="features-title">
<div class="wrap">
<div class="section-head" data-reveal><h2 id="features-title">{E(t['features_h2'])}</h2></div>
<div class="cards">{cards}</div>
<p class="more"><a class="link-arrow" href="{guide_url}">{E(guide_label)}{icon('arrow')}</a></p>
</div>
</section>

<section id="tour" aria-labelledby="tour-title">
<div class="wrap">
<div class="section-head" data-reveal><h2 id="tour-title">{E(t['tour_h2'])}</h2></div>
<div class="tour" data-reveal>
<div class="tabs" role="tablist" aria-label="{E(t['tour_label'])}" aria-orientation="vertical">{tabs}</div>
<div class="screens">{screens}</div>
</div>
</div>
</section>

<section id="about" aria-labelledby="about-title">
<div class="wrap">
<div class="section-head" data-reveal><h2 id="about-title">{E(t['facts_h2'])}</h2></div>
<dl class="facts" data-reveal>{facts}</dl>
</div>
</section>

<section id="cli" aria-labelledby="cli-title">
<div class="wrap cli">
<div data-reveal><h2 id="cli-title">{E(t['cli_h2'])}</h2><ul class="checks">{points}</ul></div>
<div class="terminal" data-reveal style="--i:1">
<div class="terminal-bar"><span>{E(t['term_title'])}</span><button type="button" data-replay>{E(t['replay'])}</button></div>
<pre data-terminal tabindex="0" aria-label="{E(t['term_title'])}">{term_static}</pre>
<form class="prompt" data-prompt hidden><label for="prompt">$</label><input id="prompt" autocomplete="off" autocapitalize="off" autocorrect="off" spellcheck="false" maxlength="80" placeholder="{E(t['prompt'])}" aria-label="{E(t['prompt'])}"></form>
</div>
</div>
<script type="application/json" id="terminal-script">{json.dumps(term_steps, ensure_ascii=False)}</script>
</section>

<section id="privacy" aria-labelledby="privacy-title">
<div class="wrap">
<div class="section-head center" data-reveal><h2 id="privacy-title">{E(t['trust_h2'])}</h2></div>
<div class="trust">{trust}</div>
</div>
</section>

<section id="guides" aria-labelledby="guides-title">
<div class="wrap">
<div class="section-head"><h2 id="guides-title">{E(t['guides_h2'])}</h2><p>{E(t['guides_lede'])}</p></div>
<div class="guide-grid">{guide_cards}</div>
</div>
</section>

<section id="install" aria-labelledby="install-title">
<div class="wrap">
<div class="section-head" data-reveal><h2 id="install-title">{E(t['install_h2'])}</h2></div>
<ol class="steps">{steps}</ol>
<div class="notes">{notes}</div>
</div>
</section>

<section id="faq" aria-labelledby="faq-title">
<div class="wrap">
<div class="section-head center" data-reveal><h2 id="faq-title">{E(t['faq_h2'])}</h2></div>
<div class="faq">{faq}</div>
</div>
</section>

<div class="wrap">
<div class="cta" data-reveal>
<img src="/assets/icon-176.png" alt="" width="88" height="88" loading="lazy">
<h2>{E(t['cta_h2'])}</h2>
<p>{E(t['cta_p'])}</p>
<div class="actions"><a class="button primary" href="{DMG}">{icon('download')}{E(t['download'])}</a><a class="button ghost" href="{REPO}/releases">{E(t['releases'])}</a></div>
</div>
</div>
</main>
<footer class="site-footer">
<div class="wrap footer-grid">
<span>© 2026 luckyfishono. All rights reserved.</span>
<nav class="footer-links" aria-label="Gloamux">{footer_links}<a href="{alt_href}" hreflang="{alt_hreflang}" lang="{alt_hreflang}" data-lang="{alt_code}">{alt_long}</a></nav>
</div>
</footer>
</body>
</html>
"""


def sitemap():
    entries = []
    home_links = "".join(
        f'\n    <xhtml:link rel="alternate" hreflang="{p["hreflang"]}" href="{SITE + p["path"]}"/>'
        for p in PAGES.values()
    ) + f'\n    <xhtml:link rel="alternate" hreflang="x-default" href="{SITE}/"/>'
    for p in PAGES.values():
        entries.append(f"  <url>\n    <loc>{SITE + p['path']}</loc>\n    <lastmod>{MODIFIED}</lastmod>{home_links}\n  </url>")
    for g in GUIDES:
        en_url = SITE + guide_path("en", g["slug"])
        zh_url = SITE + guide_path("zh", g["slug"])
        g_links = (
            f'\n    <xhtml:link rel="alternate" hreflang="en" href="{en_url}"/>'
            f'\n    <xhtml:link rel="alternate" hreflang="zh-Hant" href="{zh_url}"/>'
            f'\n    <xhtml:link rel="alternate" hreflang="x-default" href="{en_url}"/>'
        )
        for u in (en_url, zh_url):
            entries.append(f"  <url>\n    <loc>{u}</loc>\n    <lastmod>{MODIFIED}</lastmod>{g_links}\n  </url>")
    body = "\n".join(entries)
    return (
        '<?xml version="1.0" encoding="UTF-8"?>\n'
        '<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9" '
        'xmlns:xhtml="http://www.w3.org/1999/xhtml">\n'
        f"{body}\n</urlset>\n"
    )


def llms():
    t = PAGES["en"]
    facts = "\n".join(f"- {k}: {v}" for k, v in t["facts"])
    faq = "\n\n".join(f"### {q}\n\n{a}" for q, a in t["faq"])
    en_guides = "\n".join(
        f"- [{g['en']['nav_title']}]({SITE + guide_path('en', g['slug'])}): {g['en']['card_summary']}"
        for g in GUIDES
    )
    zh_guides = "\n".join(
        f"- [{g['zh']['nav_title']}]({SITE + guide_path('zh', g['slug'])})"
        for g in GUIDES
    )
    return f"""# Gloamux

> {t['app_description']}

{facts}

## Links

- [Website (English)]({SITE}/)
- [Website (Traditional Chinese)]({SITE}/zh-tw/)
- [Download Gloamux.dmg]({DMG})
- [Source code and README]({REPO})
- [User guide]({REPO}/blob/main/docs/en/USER-GUIDE.md)
- [Data protection]({REPO}/blob/main/docs/en/DATA-PROTECTION.md)
- [Release notes]({REPO}/releases)

## Guides (English)

{en_guides}

## Guides (Traditional Chinese)

{zh_guides}

## FAQ

{faq}
"""


def main():
    for key, t in PAGES.items():
        out = PUBLIC / t["file"]
        out.parent.mkdir(parents=True, exist_ok=True)
        out.write_text(version_assets(page(key)), encoding="utf-8")
        print("wrote", out.relative_to(PUBLIC.parent))
        for g in GUIDES:
            gout = PUBLIC / guide_file(key, g["slug"])
            gout.parent.mkdir(parents=True, exist_ok=True)
            gout.write_text(version_assets(guide_page(key, g)), encoding="utf-8")
            print("wrote", gout.relative_to(PUBLIC.parent))
    (PUBLIC / "sitemap.xml").write_text(sitemap(), encoding="utf-8")
    (PUBLIC / "llms.txt").write_text(llms(), encoding="utf-8")
    print("wrote public/sitemap.xml, public/llms.txt")


if __name__ == "__main__":
    main()
