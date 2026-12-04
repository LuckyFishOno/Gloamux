# Gloamux verification record

[English](VERIFICATION.md) · [繁體中文](../zh-TW/VERIFICATION.md) · [Back to README](../../README.md)

What was tested for each release, newest first. The [development guide](DEVELOPMENT.md#tests) explains how to run the tests.

## Current state

As of Gloamux 1.9.5 (build 30):

| Check | Result |
|---|---|
| Swift suite | 705 tests: 697 passed, 8 skipped, 0 failures |
| Rust remote desktop engine | 18/18 passed |
| Packaged app | Signature, arm64 binaries, and self-test 9/9 passed |
| Feature check | 60/60: every `gloamux` command group against the packaged app |
| Stress test | 19/19 phases: 30 tabs printing a million lines each at about 608,000 lines/s |
| App and command line | Every window, menu, and Settings control compared with its `gloamux` command, both ways |
| Terminal compatibility | vttest, Vim, tmux, and seeded parser fuzzing |
| Real servers | OpenSSH with PAM and a one-time code, a two-host jump, Windows RDP, Linux VNC, ZMODEM with lrzsz, and XQuartz |
| AI agents | Driven by a real MCP client against a Linux test host, with review, read-only runs, and limits |

The 8 skipped tests need three remote SSH hosts and five Xshell sample files; they pass when those are provided.

Not yet verified by hand: real kitty image programs such as `kitten icat`, ligatures with a ligature font, the dropdown hotkey on a real keyboard, the Dock bounce on the bell, and browser-panel certificate and sign-in sheets against a real device.

## Releases

| Version | Date | What was tested | Result |
|---|---|---|---|
| 1.9.5 | Dec 5, 2026 | A dead connection after typing, a network change, and a server killed under a quick connection, which reconnects by itself; cancelling Touch ID stops reconnecting; Restart session against a server that stopped answering starts at once; closing such a tab does not hang; in a packaged copy, the lost-connection form with jump hosts, the warning and the shortened output, and the spinning button during Restart session | Swift 705 (697 passed, 8 skipped), Rust 18/18, self-test 9/9, feature check 60/60 |
| 1.9.4 | Dec 4, 2026 | Reset terminal leaves a garbled terminal (alternate screen, modes, scroll region, line-drawing set) like new and keeps its text in the scrollback; Clear scrollback; Break and SIGTERM sent to a local OpenSSH server's shell, which keeps its tab, then Restart session signs in again; the same through `gloamux tabs` in a packaged copy, and the menus in the app | Swift 696 (688 passed, 8 skipped), Rust 18/18, self-test 9/9, feature check 60/60 |
| 1.9.3 | Dec 4, 2026 | Duplicate tab on a quick connection shares its connection (one TCP connection for both tabs, kept until the last closes) and opens a filled-in form after it ends; Refresh ends a connection that stopped answering within 8 seconds and the sidebar offers Reconnect; checked against a local OpenSSH server in tests and in a packaged copy (command line and app) | Swift 692 (684 passed, 8 skipped), Rust 18/18, self-test 9/9 |
| 1.9.2 | Dec 4, 2026 | AI agents with a real MCP client: review limits, focus, concurrent calls, read-only rules; dialog buttons in narrow places | Swift 689 (681 passed, 8 skipped), Rust 18/18, self-test 9/9, feature check 59/59 |
| 1.9.1 | Dec 3, 2026 | Confirmation after sending feedback | Swift 687 (678 passed, 9 skipped), Rust 18/18, self-test 9/9 |
| 1.9 | Dec 3, 2026 | `run_command`, feedback windows and `gloamux feedback`, every window and setting against the command line, command cursor, vttest, Vim and tmux, parser fuzzing | Swift 687 (679 passed, 8 skipped), feature check 59/59, stress 19/19 |
| 1.8.5 | Nov 30, 2026 | Control keys and XQuartz; PAM with a one-time code, a real jump host, Vim with Zhuyin input, Linux VNC | Swift 623 (615 passed, 8 skipped, which then passed with external hosts), Rust 18/18, feature check 52/52 |
| 1.8.1–1.8.4 | Nov 27, 2026 | Saved passwords with accessibility clients, empty Recordings and Runbooks windows, the recordings folder button | Swift 620 (612 passed, 8 skipped), checked in a packaged copy |
| 1.8 | Nov 27, 2026 | Window video history | Unit tests and a packaged copy |
| 1.7 | Nov 27, 2026 | Window video, toolbar tooltips, File Transfer and Session Log layouts | Unit tests and a packaged copy with Screen Recording |
| 1.6 | Nov 27, 2026 | Browser panel, kitty graphics, faster CJK text | Swift 592 (584 passed, 8 skipped), Rust 18/18, stress 16/16 |
| 1.5 | Nov 26, 2026 | Copy mode, paste history, inline images, ZMODEM, Compatible key exchanges | Swift 560, ZMODEM against real lrzsz with matching checksums, stress 14/14 |
| 1.4–1.4.6 | Nov 25–26, 2026 | SFTP gateways, the Session Log, session tree drag and drop, daily update checks, new-tab choice | Unit tests and packaged copies for each release |
| 1.3–1.3.2 | Nov 24–25, 2026 | Multiple jump hosts, Siri quit protection, serial discovery, terminal reset, shared-text redaction | Swift 498 (490 passed, 8 skipped) |
| 1.2.2 | Nov 24, 2026 | Powerline and Nerd Font symbols | Swift 476 (468 passed, 8 skipped), confirmed by the user |
| 1.2 | Nov 24, 2026 | Architecture review and first full stress test | Swift 469 (461 passed, 8 skipped), 81/81 packaged checks, stress 14/14 |
