# Gloamux

[English](README.md) · [繁體中文](README.zh-TW.md) · [Website](https://gloamux.gloamkit.net/)

**A native macOS workspace for SSH, file transfer, and remote desktops.**

Current release: **Gloamux 1.9.3 (build 28)**.

Gloamux keeps your servers in one window: saved connections in folders, terminals side by side, the server's files next to the shell, and Windows or Mac desktops in a tab. It is a native Mac app built with Swift, keeps everything on your Mac, and comes with the `gloamux` command line.

> **Free to download.** The source is published for inspection and has not adopted an open-source license. [Licensing details](#licensing-status).

<p align="center">
  <a href="https://github.com/LuckyFishOno/Gloamux/releases/latest"><img alt="Latest release" src="https://img.shields.io/github/v/release/LuckyFishOno/Gloamux?display_name=tag"></a>
  <img alt="macOS 14+" src="https://img.shields.io/badge/macOS-14%2B-black?logo=apple&logoColor=white">
  <img alt="Apple silicon" src="https://img.shields.io/badge/Apple%20silicon-M1%2B-black?logo=apple&logoColor=white">
  <img alt="Swift" src="https://img.shields.io/badge/Swift-SwiftUI%20%2B%20AppKit-F05138?logo=swift&logoColor=white">
  <img alt="Rust" src="https://img.shields.io/badge/Rust-RDP%20engine-000000?logo=rust&logoColor=white">
</p>

<p align="center">
  <img src="docs/assets/gloamux-workspace.png" width="1320" alt="Gloamux with a session tree of Production, Staging, and Lab folders, two terminals split side by side, and the theme gallery" />
</p>

<p align="center">
  <a href="https://github.com/LuckyFishOno/Gloamux/releases/latest/download/Gloamux.dmg"><strong>Download Gloamux</strong></a>
  ·
  <a href="https://gloamux.gloamkit.net">Website</a>
  ·
  <a href="docs/en/USER-GUIDE.md">User guide</a>
  ·
  <a href="#install">Install</a>
  ·
  <a href="#command-line">Command line</a>
  ·
  <a href="https://github.com/LuckyFishOno/Gloamux/issues">Report an issue</a>
</p>

## Why use it?

Gloamux is for people who look after servers from a Mac and would rather not juggle a terminal, an SFTP client, a remote desktop app, and a text file of hostnames. It takes the workflows of tools such as Xshell and MobaXterm and rebuilds them as a native Mac app.

| What you get | Why it matters |
| --- | --- |
| **One workspace for every connection** | SSH, SFTP, FTP/FTPS, RDP, VNC, serial, Telnet, Mosh, containers, and pods live in one folder tree. |
| **Terminals that fit the work** | Tabs, drag-to-split panes, typing into every pane at once, and 73 color themes. |
| **Files next to the shell** | A Finder-style file sidebar that follows the focused pane, plus a two-pane transfer view. |
| **Sign in once** | Passwords stay on this Mac behind the Secure Enclave, with an optional master-password vault. |
| **Guard rails for production** | Tag environments, and confirm risky commands before they run on a production server. |
| **Scriptable** | The `gloamux` command line provides session, terminal, and file operations. |
| **AI agents, with your review** | Through the local MCP server, an agent such as Claude Code works only in the sessions you allow. Its commands wait for your review in Gloamux unless you let plain read-only ones run on their own, and it never sees a password or key. |
| **Private by default** | No account or telemetry. Saved-host reachability probes and update checks can each be turned off in Settings. |

## See it

<p align="center">
  <img src="docs/assets/gloamux-workspace.gif" width="1000" alt="Typing in one terminal, splitting a second server beside it, changing the theme, downloading files in the two-pane view, and the Session Log" />
</p>

Split servers side by side, change the theme, and switch to the two-pane view to copy files with a resumable queue.

<p align="center">
  <img src="docs/assets/gloamux-sftp.gif" width="1000" alt="Pasting an sftp command once, saving it as a session, and the question the server asks at sign-in" />
</p>

For a gateway that only allows `sftp` with a session key, paste the command once. Gloamux saves it as a session, copies its files, and later asks only for a new key, which it never stores.

<p align="center">
  <img src="docs/assets/gloamux-history.png" width="1000" alt="Session Log listing connections, with the selected one's jump host, port forwarding, commands, and files in order" />
</p>

Every connection leaves a record: when, where, through which jump hosts, the commands run in it, the files copied or changed, and how it ended. Search it, read it, or download it as a log.

<p align="center">
  <img src="docs/assets/gloamux-agents.gif" width="1000" alt="An agent's read-only grep runs on its own, then a gzip command waits in a review sheet with the agent, session, destination, and reason until Run is clicked" />
</p>

An AI agent such as Claude Code works only in the sessions you allow. A plain read-only command can run on its own and shows a note in the pane; anything else waits for **Run**, and its output and exit status go back to the agent.

<p align="center">
  <img src="docs/assets/gloamux-new-connection.png" width="1320" alt="The New connection tab with the RDP section open, showing resolution, Retina, connection quality, and clipboard options" />
</p>

New connection lists Local, SSH, RDP, VNC, and Other connection. A remote desktop can go through an SSH tunnel and pick its resolution, Retina rendering, and connection quality.

## Features

- **Terminal** · Tabs, drag-to-split panes, local shell, click to move the cursor in a command, shell integration (prompt marks, command status, notifications), find, logs, text recordings with secrets masked, window videos (MP4 or MOV), and 73 themes. Keyboard copy mode, paste history, line timestamps, sixel, iTerm2, and kitty inline images, `sz` and `rz` (ZMODEM), and a dropdown window on a hotkey.
- **SSH** · Passwords, Ed25519, ECDSA, and RSA keys, `ssh-agent`, Secure Enclave keys, keyboard-interactive (PAM) sign-in, gateways that take a session key in place of the user name, up to eight jump hosts listed in order with a route that shows each hop, SOCKS and HTTP proxies, port forwarding, agent forwarding, X11 through XQuartz, and a Compatible key exchange setting for older servers and network devices.
- **Files** · A file sidebar that follows the focused pane, a two-pane transfer view with a resumable queue, Quick Look, and editing remote files in Mac apps, over SFTP, SCP, FTP, and FTPS. Paste an `sftp` command once to keep it as a session.
- **Remote desktop** · RDP with Network Level Authentication and VNC, including macOS Screen Sharing, in a Gloamux tab, with an optional SSH tunnel and a shared clipboard.
- **Browser panel** · A browser beside the terminal, shown by Safari's engine (WebKit), with its pages as tabs in the panel header, a width you can drag, and sign-ins kept in memory until Gloamux quits.
- **Other connections** · Serial ports, Telnet, Mosh, Docker containers, Kubernetes pods, and AWS Systems Manager sessions.
- **Session Log** · A record of every connection with its commands, jump hosts, port forwarding, and files, to view, search, or download.
- **Safety** · Production, Staging, Test, and Development tags, confirmation of risky commands, host key review and history, and a workspace lock.
- **Bring your sessions** · Import from Xshell, MobaXterm, PuTTY or KiTTY, OpenSSH, and CSV, and export without passwords. Find hosts with Bonjour, Tailscale, and AWS.
- **Automation** · Quick commands, output triggers, Markdown runbooks, the command palette, Spotlight, Shortcuts, and `gloamux://` links.
- **AI agents** · `gloamux mcp` lets an agent list and open the sessions you allow, read the output you share, and run commands that return their output and exit status after you review them. Plain read-only commands can run on their own in a session you choose, never in production, and every request is kept in an activity list.
- **Make it yours** · Default, Classic, and Workbench layouts, an adjustable app text size, and an interface in English, Traditional Chinese, Simplified Chinese, Japanese, and Spanish.

The [user guide](docs/en/USER-GUIDE.md) explains every feature step by step and lists every menu item, keyboard shortcut, setting, and command.

## Install

Gloamux needs macOS 14 or later on an Apple silicon Mac (M1 or newer).

1. Download the latest [`Gloamux.dmg`](https://github.com/LuckyFishOno/Gloamux/releases/latest/download/Gloamux.dmg).
2. Open the disk image and drag **Gloamux.app** onto **Applications**.
3. Open **Gloamux** from Applications.

## First launch

The download is not notarized by Apple, so macOS asks you to approve it once. If macOS shows **“Gloamux” Not Opened**:

1. Click **Done**.
2. Open **System Settings › Privacy & Security** and scroll to **Security**.
3. Click **Open Anyway** for Gloamux, authenticate if asked, and click **Open**.

After that, Gloamux opens normally and keeps itself up to date through **Gloamux › Check for Updates**.

## First use

- Choose **File › New connection** (⇧⌘N) and pick Local, SSH, RDP, VNC, or Other connection. ⌘T opens a local terminal.
- After a password works, choose **Save** to keep the connection in the Session Manager. Double-click it later to open a new tab.
- Drag a tab onto the edge of a pane to split it. ⌘D and ⇧⌘D split the current pane.
- Use the toolbar's **Files** button for the server's files, and **File Transfer** for the two-pane view.
- Import existing sessions from the toolbar's **New connection** menu › **Import sessions**.

## Command line

The app includes the `gloamux` command, and `gloam` as a short name for it:

```sh
export PATH="/Applications/Gloamux.app/Contents/Resources/bin:$PATH"

gloamux sessions list
gloamux ssh "Work server"
gloamux files get --session "Work server" /var/log/app.log ./app.log
gloamux tabs run TAB_ID "uptime"
```

Run `gloamux --help`, or see the [command-line reference](docs/en/USER-GUIDE.md#20-command-line-reference) for every command.

### AI agents (MCP)

Turn on **Settings › Agents**, allow the sessions an agent may use, and add the command shown there to your agent, for example:

```sh
claude mcp add gloamux -- /Applications/Gloamux.app/Contents/Resources/bin/gloamux mcp
```

See [AI agents](docs/en/USER-GUIDE.md#15-ai-agents-mcp) in the user guide for what an agent can do and how review works.

## Build from source

Needs Xcode with the macOS SDK and Rust 1.94 or later.

```sh
git clone https://github.com/LuckyFishOno/Gloamux.git
cd Gloamux
./Gloamux/scripts/package-app.sh
open build/Gloamux.app
```

The [development guide](docs/en/DEVELOPMENT.md) covers the source layout and tests.

## Privacy

Gloamux keeps its data on your Mac, in `~/Library/Application Support/Gloamux`. It has no account and sends no analytics or telemetry. Passwords are protected with the Secure Enclave or an optional master-password vault, and exports leave them out. See [Data protection](docs/en/DATA-PROTECTION.md) for details.

## Documentation

Every document has an English and a Traditional Chinese version, in [`docs/en`](docs/en) and [`docs/zh-TW`](docs/zh-TW).

| Document | What it covers |
|---|---|
| [User guide](docs/en/USER-GUIDE.md) | Every feature step by step, with references for menus, shortcuts, settings, and commands |
| [Data protection](docs/en/DATA-PROTECTION.md) | What Gloamux stores and how it is protected |
| [Development guide](docs/en/DEVELOPMENT.md) | Source layout, architecture, tests, and third-party notices |
| [Roadmap](docs/en/ROADMAP.md) | What each release added and what comes next |
| [Verification](docs/en/VERIFICATION.md) | What was tested for each release |
| [Releasing](docs/en/RELEASING.md) | Building the DMG and publishing a release |
| [Theme inventory](docs/en/THEME-INVENTORY.md) | The sources of the bundled color themes |

## Licensing status

Gloamux is currently available to download and try for free. It has not adopted MIT or any other open-source license. The source is published for inspection; third-party components remain under their own licenses, see the [third-party notices](docs/en/DEVELOPMENT.md#third-party-notices).
