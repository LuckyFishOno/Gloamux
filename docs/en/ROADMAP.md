# Gloamux roadmap

[English](ROADMAP.md) · [繁體中文](../zh-TW/ROADMAP.md) · [Back to README](../../README.md)

The [verification record](VERIFICATION.md) includes the November 25, 2026 local serial/terminal checks and the November 24 full application stress baseline.

The [feature backlog](FEATURE-BACKLOG.md) tracks documented workflows from Xshell 8 and MobaXterm 26.6, including their macOS counterparts. Tabby and Termius inform workspace navigation and appearance.

Current release is **Gloamux 1.9.2 (build 27)**, a fix release of 1.9, the final feature release of the free version. Later fixes ship as 1.9.x releases. The application and CLI ship together, and Sparkle updates are available from 1.1.

Included in 1.9.2 (build 27): AI agent fixes found by testing with a real MCP client: `systemctl -H` and `-M` forms no longer run as read-only commands; a command waiting for review no longer brings Gloamux in front of the app you are using; `gloamux mcp` answers an agent's other calls while a command waits; at most 20 commands wait for review and a command not reviewed in 15 minutes expires; repeated requests show once in **Activity** with a count, and refused requests, also those made while the workspace is locked, are kept; terminal control characters are removed from command output before it reaches the agent. Dialog buttons in narrow places, such as the certificate card in the browser panel, stack instead of being cut and widening the panel. See the [verification record](VERIFICATION.md).

Included in 1.9 (build 25): AI agents' `run_command`, which returns a command's output and exit status after review, or at once for plain read-only commands in a session that allows them (never in production); **Help › Send Feedback** and **Help › Report Problem** windows, an occasional reminder to rate Gloamux, `gloamux feedback`, and **Help › Gloamux Help** opening the user guide; the command-line fixes and additions from the GUI and command-line comparison; click to move the cursor in a command and ↑ and ↓ between the lines of a multi-line command; VT100 and VT220 compatibility checked with vttest (line drawing in G0 and G1, the British set, REP, horizontal scrolling, newline mode, soft reset, and the reports vttest asks for); fixes found by parser fuzzing (a crash on a zero-width character that cannot join the one before it, half-erased wide characters, and a stray replacement character after a cut UTF-8 sequence); `updates.check-automatically` on the command line; Import of all settings quitting and reopening as it should; and the Swift, Rust and website style baselines. See the [verification record](VERIFICATION.md).

Included in 1.8 (build 19): the Recordings window keeps a history of window videos. A video moved or deleted in the Finder stays on the list marked **File not found** until it is removed, **Clear History** empties the list and keeps the files, each video shows a thumbnail, its name, and when it started, and `gloamux videos` gains `forget`, `clear`, and `exists`. See the [verification record](VERIFICATION.md).

Included in 1.7 (build 18): window videos (the whole workspace window as MP4 or MOV, without sound, saved in Downloads by default, with `gloamux videos`); each toolbar button in the Default layout shows its own tooltip, where the Browser, Files, Quick commands, and Color theme buttons all showed "Browser"; and **File Transfer** and the **Session Log** keep room for their columns beside a wide right panel, keep the transfer arrows centered, and show the log one column at a time when the window is narrow. See the [verification record](VERIFICATION.md).

Included in 1.6 (build 17): the kitty graphics protocol, the terminal's size in pixels for image programs, faster CJK text (about 19 to about 70 MB/s), a fix for a reconnected terminal that wrote over the earlier connection's text, a fix for an open remote desktop tab that kept its old host and port after its saved session was edited, and a browser panel beside the terminal: WebKit pages as tabs in the panel header, in a panel you can drag as wide as the window. See the [verification record](VERIFICATION.md).

Included in 1.5 (build 16): keyboard copy mode, paste history, line timestamps, sixel and iTerm2 inline images, ZMODEM (`sz` and `rz`), a dropdown window on a hotkey, copy on select, middle-click paste, word characters for double-click, paste trimming and joining, ligatures, line and character spacing, minimum contrast, wide ambiguous-width characters, a Dock bounce on the bell, xterm keys for Shift, Option, and Control combinations, Compatible SSH key exchanges (`diffie-hellman-group16-sha512` and `group14-sha256`), the Mac's `LANG` and `LC_*` offered to SSH shells, and fixes for EC keys in PKCS#8 files and for clicks that selected a line while output arrived.

Included in 1.4.6 (build 15): **Settings › Terminal › New tabs open** chooses what the **+** buttons open, Terminal settings are grouped under headings, pickers stay open after a click on their name, and the terminal keeps its whole screen in view.

Included in 1.4.5 (build 14): Gloamux checks for a new version once a day by default.

Included in 1.4.4 (build 13): session tree drag and drop that keeps working while the list scrolls, folders that change places, Mac sidebar keys in the session tree, and consistent dialog buttons.

Included in 1.4.3 (build 12): the **Session Log** records whether each `ssh` run in a terminal connected or failed, with the reason.

Included in 1.4.2 (build 11): the **Session Log** records the commands run in each connection, the jump hosts and proxy it went through, port forwarding, and file changes.

Included in 1.4.1 (build 10): the connection history is a third view in the Default toolbar, **Session Log**, with buttons in Classic and Workbench.

Included in 1.4 (build 9): sessions saved from a pasted `sftp` command, sign-in with a session key, connection history, `gloamux sftp` and `gloamux history`, and a sign-in fix for names whose first address refuses the connection.

Included in 1.3.2 (build 8): the serial form discovers devices on opening and refreshes while visible, fills a blank new target for one USB adapter, and preserves saved or typed paths. Terminal resets now keep the current grid size after resizing, preventing an out-of-bounds redraw. See the [verification record](VERIFICATION.md).

Latest verification: the 1.9 release entry and the December 2 and 3 entries in the [verification record](VERIFICATION.md), including the GUI and command-line comparison outside Settings. Control-key and XQuartz fixes ship in 1.8.5 (build 24). Release packaging checks are recorded separately in VERIFICATION; longer-term backlog items are separate.

## First milestones

1. Establish the shared application operations and product CLI with saved session listing and connection by profile.
2. Extend the CLI file commands with the remaining file workspace operations.
3. Extend the CLI with remaining GUI operations and live workspace controls.
4. Extend the same shared operations to the local MCP server and the next connection types.

## Command line and MCP

- [x] **CLI parity for supported operations.** Provide `gloamux` commands for app operations in scope. Cover session and folder management, import, authentication and host-key review, terminal and tab control, file transfers, forwarding, saved commands, appearance, and workspace preferences. Apply the same requirement to each new connection type. Commands that display a window can ask the running app to open or arrange it. Covered so far: agent access status, history, and revocation (granting stays in the app), sessions, folders, other connections (serial ports, Telnet, Mosh, containers, pods, and SSM) and the serial devices list, every SSH connection option (`sessions options`), remote desktop tunnels and display options, the browser panel (`gloamux web`), host key removal, export, and history clearing, host discovery, recordings, tab recording, shell integration, and the terminal or file transfer view, environment tags, import and export, exporting and importing all settings, host keys and their history, `gloamux ssh`, quick connections, tabs and terminals across windows, splits, per-tab colors and highlights, file transfers, forwarding, quick commands, output triggers, runbooks, settings, layout, themes, and locking. Remote desktop keyboard and pointer interaction takes place in the app and is outside CLI parity. Feedback forms/reminders are also exempt from per-control parity by owner decision; the App's Send Feedback and Report Problem windows and a basic `gloamux feedback` submission command ship in 1.9. Creating, unlocking, or changing the vault and showing saved passwords stay in the app on purpose.
- [ ] **GUI and CLI workflow verification.** Run each in-scope workflow through both entry points. Remote desktop keyboard and pointer input, agent access grants, and vault setup, unlock, changes, and saved-password display remain app-only by design.
- [x] Share application operations, workspace data, and live session identifiers between the GUI and CLI. Start with session listing and connection by saved profile. Provide stable exit codes and structured output for automation where applicable. Verify each feature through both entry points before marking it complete.
- [x] **Local MCP server.** Expose selected application operations over [MCP stdio](https://modelcontextprotocol.io/specification/2025-11-25/basic/transports). Allow an agent to list approved sessions, open or locate an approved connection, read a user-shared excerpt of terminal output, and prepare a command for review in Gloamux. Done as `gloamux mcp`, which forwards each tool call to the running app.
- [x] Provide opt-in MCP access, per-session permissions, a visible activity history, and immediate revocation. Show the full command and destination before execution and require confirmation in Gloamux. Keep credentials inside Gloamux and bind approvals to a specific live session.
- [x] **Agent command basics.** `run_command` runs a command beside the terminal on an SSH connection and returns its output and exit status, after review in Gloamux. A per-session setting lets plain read-only commands run without review, never in production sessions and never for programs that reach the network. A notification says when an agent waits while Gloamux is in the background, and the pane shows what an agent ran.

## File transfers

- [x] **SFTP GUI.** Browse, upload, download, rename, and delete files over an existing SSH connection. Saved profiles can open directly to the file browser.
- [x] **SFTP layout.** Show remote files beside the terminal in the Workbench side rail, optionally following the shell's folder.
- [x] **Remote file tree and File Transfer window.** The Default layout's right sidebar shows the focused pane's files as a folder tree: the server's login folder, or this Mac's home folder for the local terminal. A two-pane view (this Mac and a server, like WinSCP or FileZilla) takes the Default layout's main window and opens in its own window from the Classic and Workbench layouts. It provides Finder drag and drop, recursive folder transfers, a queue with cancellation, replace-or-skip conflict handling, and pipelined SFTP reads and writes.
- [x] **SFTP workspace and CLI.** Directory following, hidden files, multiple selection, multi-file upload and download from the file sidebar, per-transfer progress, Quick Look, removing folders with their contents, permissions, dragging to Finder, transfer resume, and remote editing with explicit upload and conflict handling are done. `gloamux files` provides the same file operations: listing, details, upload and download of files and whole folders with resume, folders, renaming, removal of files and folders with their contents, and permissions.
- [x] **SFTP gateways.** Paste an `sftp` command once to save it as a session that asks only for a session key, and keep a history of every connection.
- [x] **FTP and FTPS GUI.** Connect with saved profiles and use the file browser and queue. Passive FTP, explicit and implicit FTPS, certificate verification, and protected data connections have loopback tests.
- [x] **SCP GUI.** Upload and download using legacy SCP and the saved SSH authentication. Choose SCP, SFTP, or SCP fallback. The fallback and both transfer directions are tested against OpenSSH with SFTP disabled.
- [x] **File CLI across protocols.** Use saved profiles to list, inspect, upload, download, resume supported transfers, rename, create and remove directories, remove files, and set permissions through SFTP, SCP, FTP, and FTPS.
- [x] **Workspace CLI foundation.** Manage saved sessions and folders, import profiles, review SSH host keys, control tabs, manage SSH forwards and quick commands, and select a theme. Provide JSON output, exit codes, and Zsh and Bash completion.
- [x] **Transfers across protocols.** Progress, cancellation, overwrite handling, the queue, keeping existing files intact on failure, retries after a broken connection, and resume for SFTP and FTP are shared and tested on disposable fixtures.

## SSH and terminal

- [x] Three workspace layouts (Default, Classic, and Workbench) with a toolbar menu that applies at once, a persisted choice, and CLI get/set. The Classic toolbar and the Workbench ribbon reach the session log, highlight sets, triggers, the workspace lock, MultiExec, XQuartz, saved passwords, and the tunnel list.
- [x] Preview and import OpenSSH configuration with includes, wildcard defaults, agent settings, and jump routes. Support Ed25519, ECDSA, and RSA key files and agent keys, up to eight jump hosts, and SOCKS4/4a/5 and HTTP CONNECT proxies.
- [x] Start and stop local, reverse, and dynamic forwarding in the app. Save rules in a connection profile and start them after connect.
- [x] Use Touch ID to reopen the password vault during the same app launch. Create, show, and regenerate an app-managed Secure Enclave SSH key without per-connection Touch ID.
- [x] Save a password or key passphrase on this Mac after it first signs in, so it connects after a restart without unlocking. Optionally ask for Touch ID or the Mac password on every connection.
- [x] Keyboard-interactive authentication and multi-factor login, including multi-round prompts and public key plus verification code, through RFC 4256 support added to the vendored NIOSSH.
- [x] Verify keyboard-interactive sign-in against a real OpenSSH server with PAM and a one-time code. The SSH client and packaged CLI passed password + TOTP authentication, invalid-code refusal, and cancellation coverage; see the verification record.
- [x] Per-session SSH agent forwarding and Ed25519 key file generation.
- [x] A per-session **SSH algorithms** choice: Modern (elliptic-curve key exchanges only) or Compatible, which adds `diffie-hellman-group16-sha512` and `diffie-hellman-group14-sha256` for older servers and network devices.
- [x] Connection recovery: a configurable keepalive, a check after the Mac wakes, and optional automatic reconnect for saved sessions.
- [x] Multi-pane workspace: split any pane side by side or stacked without a pane limit, drag dividers, maximize and restore a pane, and type into all panes at once.
- [x] Reopen the last launch's tabs, select tabs by number, reorder and rename tabs, confirm before closing, lock the workspace, and run startup commands per session.
- [x] Tab duplication, and moving a tab to its own window and back to the tab bar.
- [x] Saved quick commands with search, insertion, and confirmation before running.
- [x] Shell integration: OSC 133 prompt marks (jump between prompts, select output, exit status, notifications for long commands in hidden tabs), OSC 7 folders for new tabs and the file tree, and OSC 8 and detected links. Also the ⌘⇧P command palette, recordings with secret redaction and asciinema export, Markdown runbooks, environment tags with confirmation of risky commands, and `docker`, `kubectl`, and SSM sessions.
- [x] Terminal search with regular expressions, session logs, the bell, fonts and zoom, cursor shapes, background opacity, scrollback length, per-session encodings, input method composition, mouse and focus reporting, multiline paste preview, and opt-in OSC 52 clipboard writes.
- [x] Output triggers that notify, play a sound, or mark the tab when a line matches.
- [x] Output and disconnect indicators on tabs, besides a finished long command and the bell.
- [x] Rewrap text when the terminal width changes.
- [x] Keyboard copy mode, paste history, line timestamps, sixel and iTerm2 inline images, ZMODEM `sz` and `rz` with progress and cancel, and a dropdown window on a global hotkey. Copy on select, middle-click paste, word characters, paste trimming and joining, ligatures, line and character spacing, minimum contrast, and wide ambiguous-width characters.
- [x] Verify Vim editing, tmux split/switch/detach shortcuts and the current Zhuyin input method, including candidate placement and arrow-key selection. See the verification record for scope.
- [x] Session import and export, including MobaXterm and CSV. Support sharing profiles with a team without including credentials. Imports also read PuTTY and KiTTY registry exports and Gloamux sessions files; exports write Gloamux sessions files, CSV, and OpenSSH configuration without passwords.

## Other connections

- [x] **Embedded RDP and VNC.** Save both protocols in the session tree. Sign in, view the desktop, and use the keyboard and pointer in a Gloamux tab. Local fixtures cover RDP certificate approval and NLA, and verify frame decoding and input for both protocols.
- [x] RDP resolution changes, full screen, and reconnection. VNC clipboard. RDP and VNC through an SSH tunnel.
- [x] RDP clipboard text.
- [x] Verify desktop workflows on a real Windows server.
- [x] VNC verified by the project owner. See the verification record for scope.
- [x] Open built-in or USB serial devices with configurable baud rate, data bits, parity, stop bits, and flow control.
- [x] Forward X11 from a trusted SSH shell to XQuartz. The loopback test checks authorization replacement, rejected connections, and shell teardown.
- [x] Open Mosh sessions using the installed client and Telnet sessions with built-in negotiation for terminal type and window size.
- [x] Verify X11 rendering and input with XQuartz. Remote rendering and bidirectional clipboard passed; the owner confirmed typing, arrows, Backspace and clicking with the current ABC layout.

## Utilities and team use

- [x] A menu bar item with quick connect, recent sessions, and saved tunnels; saved sessions in Spotlight and Shortcuts; Quick Look for remote files; host discovery through Bonjour, Tailscale, and AWS; reachability in the session tree; and a host key history.
- [x] **Browser panel.** A browser beside the terminal, shown with WebKit, with its pages as tabs in the panel header and sign-ins kept in memory until Gloamux quits.
