# Gloamux

[English](README.md) · [繁體中文](README.zh-TW.md) · [Website](https://gloamux.gloamkit.net/)

**A native macOS workspace for SSH, file transfer, and remote desktops.**

Current release: **Gloamux 1.9.2 (build 27)**.

Gloamux keeps your servers in one window: saved connections in folders, terminals side by side, the server's files next to the shell, and Windows or Mac desktops in a tab. It is built with Swift, SwiftUI, and AppKit, keeps everything on your Mac, and provides the `gloamux` command line for session management, terminal control, file transfers, and workspace settings. Remote desktop keyboard and pointer input uses the app. Vault setup, unlocking, and secret display also stay in the app.

> **Free to download.** Gloamux 1.9 is the final feature release of the free version; it stays free and keeps receiving 1.9.x fix releases. The source is published for inspection and has not adopted an open-source license. Future paid versions may be offered. [Licensing details](#licensing-status).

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
  <a href="#first-launch">First launch</a>
  ·
  <a href="#command-line">Command line</a>
  ·
  <a href="#build-from-source">Build from source</a>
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

## Requirements

- macOS 14 or later
- Apple silicon Mac, M1 or newer

Intel Macs are not currently supported.

## Install

1. Download the latest [`Gloamux.dmg`](https://github.com/LuckyFishOno/Gloamux/releases/latest/download/Gloamux.dmg).
2. Open the disk image.
3. Drag **Gloamux.app** onto **Applications**.
4. Open **Gloamux** from Applications.

## First launch

The downloadable build is ad hoc signed and is not notarized, so macOS asks you to approve it the first time. Follow the approval steps below for this build.

If macOS shows **“Gloamux” Not Opened**:

1. Click **Done**.
2. Open **System Settings**.
3. Go to **Privacy & Security**.
4. Scroll to **Security**.
5. Click **Open Anyway** for Gloamux.
6. Authenticate if macOS asks.
7. Click **Open**.

After this one-time approval, Gloamux opens normally. To skip this step, [build it from source](#build-from-source).

## Updates

Gloamux 1.1 and later update themselves. Choose **Gloamux › Check for Updates**, or let Gloamux check once a day: it asks the second time it opens, and **Check for updates automatically** in **Settings › General** changes the answer. Gloamux shows what changed, checks the download against its signing key, installs it, and reopens. Gloamux 1.0 has no updater, so replace it once with the newer DMG the same way you installed it.

## First use

- Choose **File › New connection** (⇧⌘N) and pick Local, SSH, RDP, VNC, or Other connection. ⌘T opens a local terminal.
- After a password works, choose **Save** to keep the connection in the Session Manager. Double-click it later to open a new tab.
- Drag a tab onto the edge of a pane to split it. ⌘D and ⇧⌘D split the current pane.
- Use the toolbar's **Files** button for the server's files, and **File Transfer** for the two-pane view.
- Import existing sessions from the toolbar's **New connection** menu › **Import sessions**.

## Command line

The app bundle includes the `gloamux` command, and `gloam` as a short name for it:

```sh
export PATH="/Applications/Gloamux.app/Contents/Resources/bin:$PATH"
```

```sh
gloamux sessions list
gloamux sessions add "Work server" ssh server.example.com deploy
gloamux sessions options "Work server" jump=Bastion x11=on
gloamux ssh "Work server"
gloamux files get --session "Work server" /var/log/app.log ./app.log
gloamux files put --session "Work server" ./build.tar.gz /srv/releases/ --overwrite
gloamux sessions from-sftp "Report gateway" 'sftp -P 4997 KEY@gateway.example.com'
gloamux sftp "Report gateway"
gloamux history list
gloamux tabs list
gloamux tabs run TAB_ID "uptime"
gloamux tabs read TAB_ID 50
gloamux forwards start TAB_ID local 8080 localhost 80
gloamux web show https://192.0.2.10
gloamux hosts discover bonjour
gloamux settings set terminal.font-size 14
gloamux config export ~/Gloamux.gloamuxconfig
```

`gloamux files` speaks SFTP, SCP, FTP, and explicit and implicit FTPS with the saved session's sign-in, proxy, jump hosts, and host trust. Pass `--password-stdin` for a one-time password, `--vault-password-stdin` to unlock the vault for one command, and `--host-key` with a fingerprint you verified for a server seen for the first time. Supplied credentials are never saved.

`gloamux sftp` signs in once and then takes `sftp` commands, from a saved session, the usual `sftp` options, or a whole pasted command with `--command`. `gloamux history` lists, exports, and removes connection records.

`gloamux tabs`, `gloamux web`, and `gloamux commands send|run` act on the running app; tab IDs from `gloamux tabs list` work in every window. Management commands return JSON, and file commands accept `--json`. Exit codes are 0 for success, 1 for a failed operation, 2 for invalid usage, and 130 when Ctrl-C stops a command. Run `gloamux --help`, or `gloamux <command> --help` for each command.

The [command-line reference](docs/en/USER-GUIDE.md#20-command-line-reference) in the user guide lists every command.

For shell completion, run `source <(gloamux completion zsh)` in Zsh (after `autoload -Uz compinit && compinit`), or save `gloamux completion bash` to a file and `source` it in Bash.

### AI agents (MCP)

`gloamux mcp` lets an AI agent work with Gloamux over the [Model Context Protocol](https://modelcontextprotocol.io). Turn it on in **Settings › Agents**, allow the sessions an agent may use, and add the command shown there, for example:

```sh
claude mcp add gloamux -- /Applications/Gloamux.app/Contents/Resources/bin/gloamux mcp
```

The agent can list and open allowed sessions, read output you share, and run commands on SSH sessions, getting their output and exit status. A command runs only after you review it in Gloamux, unless you let plain read-only commands such as `ls` or `df` run on their own in a session; production sessions always ask. Agents never receive passwords or keys. `gloamux agents status|history|clear-history|review|revoke|off` shows and narrows access.

## Build from source

### Prerequisites

- Apple silicon Mac running macOS 14 or later
- Xcode with the macOS SDK
- Rust 1.94 or later, for the RDP and VNC engine

### Build

```sh
git clone https://github.com/LuckyFishOno/Gloamux.git
cd Gloamux
./Gloamux/scripts/package-app.sh
open build/Gloamux.app
```

To build only the command line, run `swift build --package-path Gloamux --product gloamux`.

### Run tests

```sh
swift test --package-path Gloamux
cd Gloamux/RDP && cargo test --release
```

The Swift suite has about 690 tests, including loopback SSH, SFTP, FTP, and forwarding servers. A few checks against configured remote hosts and sample Xshell files are skipped when those are not present.

## Local data and privacy

Gloamux keeps its data on your Mac:

```text
~/Library/Application Support/Gloamux
```

Saved connections, host keys, quick commands, runbooks, recordings, and logs are stored there. Passwords that sign in are kept with a Secure Enclave key, or in the optional vault sealed under your master password. Exports and configuration backups leave out passwords remembered on this Mac. Gloamux has no account and sends no analytics or telemetry; network requests include the servers you open, browser pages, searches and downloads you request, plus the optional reachability check of saved hosts, which you can turn off in **Settings › Safety**, and the daily check for a new version on GitHub, which you can turn off in **Settings › General**. See [Data protection](docs/en/DATA-PROTECTION.md) for the full inventory.

Gloamux was called Termac, and MShell before that. The first launch moves data and settings from the newest earlier name, and older exports still import.

## Documentation

Gloamux 1.9 passed the full Swift suite, the feature check of every command group, and the stress test on December 3, 2026. See the [verification record](docs/en/VERIFICATION.md) for coverage and remaining checks.

Every document has an English and a Traditional Chinese version, in [`docs/en`](docs/en) and [`docs/zh-TW`](docs/zh-TW).

| Document | What it covers |
|---|---|
| [User guide](docs/en/USER-GUIDE.md) | Every feature step by step, with references for menus, shortcuts, settings, and commands |
| [Data protection](docs/en/DATA-PROTECTION.md) | What Gloamux stores, how it is protected, and what is planned |
| [Development guide](docs/en/DEVELOPMENT.md) | Source layout, architecture, tests, and third-party notices |
| [Releasing](docs/en/RELEASING.md) | Updating the docs, building the DMG, and publishing a release |
| [Roadmap](docs/en/ROADMAP.md) and [feature backlog](docs/en/FEATURE-BACKLOG.md) | What is done and what comes next |
| [Theme inventory](docs/en/THEME-INVENTORY.md) | The sources of the bundled color themes |

## Licensing status

Gloamux is currently available to download and try for free. Version 1.9 is the final feature release of the free version, and later fixes for it ship as 1.9.x releases. It has not adopted an open-source license, including MIT. The source is published for inspection; please contact the author for permission to modify, redistribute, or commercially use it. Third-party components remain under their own licenses; see the [third-party notices](docs/en/DEVELOPMENT.md#third-party-notices).

Future paid versions may be considered based on community feedback. Pricing and licensing terms have not been decided, and the current free availability is not a promise of permanent free access or free updates.

## Contributing

Bug reports and feature suggestions are welcome, on GitHub or, from 1.9, in the app: **Help › Report Problem** sends a report with an optional email for a reply, and **Help › Send Feedback** takes a star rating and a comment. Neither attaches anything from your terminals, hosts, or files. Before submitting code, please open an issue to discuss the proposed change and agree on contribution terms, including its use in a possible future paid version. Useful reports include your macOS version, Mac model, the kind of connection (SSH, SFTP, RDP, VNC, and so on), the server software if you know it, and a screenshot or short recording for interface issues. Leave out hostnames, user names, and keys you do not want to share.

If Gloamux is useful to you, starring the repository helps other Mac users find it.

Gloamux is an independent project and is not affiliated with or endorsed by Apple, Microsoft, NetSarang, or Mobatek. macOS is a trademark of Apple Inc. Xshell, MobaXterm, Windows, and Remote Desktop are trademarks of their respective owners.
