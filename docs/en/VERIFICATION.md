# Gloamux release validation

[English](VERIFICATION.md) · [繁體中文](../zh-TW/VERIFICATION.md) · [Back to README](../../README.md)

## Gloamux Free 1.1.0

- The [release notes](https://github.com/LuckyFishOno/Gloamux/releases/tag/v1.1.0) record the release build, Swift and Rust results, package checks, and DMG checksum.
- Terminal regression coverage includes the `xterm-256color` default, saved terminal preferences, and SSH and Telnet terminal-type negotiation. The suite also covers tab bar scrolling and SSH exit while connections are still forwarding.

The development record below includes checks from before the Free/Plus split. Browser, recording, and captured-response cases refer to features retained in Plus.

## Functional coverage established during development

The following checks ran during development, through December 8, 2026. They are evidence for included features, not a claim that every external environment was tested again for this package.

| Area | Established coverage |
|---|---|
| App and command line | Every in-scope window, menu, and Settings control compared with its `gloamux` command in both directions; packaged feature checks covered 60 operations. Remote desktop input, agent grants, and sensitive vault operations remain app-only by design. |
| Terminal | VT100/VT220 regression cases, vttest, Vim editing, tmux split/switch/detach, seeded parser fuzzing, Powerline/Nerd Font symbols, and owner-confirmed Zhuyin composition and candidate placement. |
| SSH and authentication | Local OpenSSH fixtures, real password + PAM/TOTP sign-in, invalid-code refusal and cancellation, key-file and agent sign-in to two remote hosts, and a jump through one host to the other. The December 6 external-fixture run passed all 710 tests then present, with no skips. |
| Connection recovery | Typing without output, wake/network changes, quick-connection recovery, cancelling Touch ID, stopping reconnect during its countdown, restarting an unresponsive shell, closing without hanging, and preserving the original desktop connection-loss reason. |
| File transfer | SFTP/SCP folder downloads, SFTP resume, byte-for-byte comparisons, FTP/FTPS fixtures, SCP fallback with SFTP disabled, temporary-file replacement, cancellation, overwrite protection, and restoring missing folder members on retry. |
| Transfer queue | A small file completed during a larger download; synthetic throughput opened five slots and later reduced the limit to two; active/waiting cancellation and overlapping-path ordering were covered. A local 48 MB SFTP download survived normal shell logout on the same SSH connection, matched the source, and allowed a new shell. |
| Default layout | Mounted Session Log view search/selection/scroll restoration, searching captured command output and opening its timestamp, file-transfer destination changes preserving the local directory, and retrying sign-in before returning to SFTP. A focused run passed 58 tests with no skips. |
| Session Log exports | GUI and CLI TXT/CSV/JSON generation runs in the background. Exports containing multiline command output matched byte for byte and used `0600` permissions. Eight regression tests and a temporary performance probe passed. |
| Import formats | All five Xshell fixture tests passed: 20 color schemes and the 24-binding key map round-tripped byte for byte; the highlight sample parsed and matched expected text. OpenSSH, PuTTY/KiTTY, MobaXterm, CSV, and Gloamux format behavior also has automated coverage. |
| Remote desktops and X11 | Real Windows RDP, owner-confirmed VNC, Linux VNC over an SSH tunnel with shared control, XQuartz rendering and bidirectional clipboard. The owner confirmed ABC typing, arrows, Backspace, and clicking. Local fixtures cover RDP certificate approval/NLA and protocol frame/input handling. |
| AI agents | Real MCP client against a Linux fixture: command review, read-only runs, session permissions, network-command refusals, concurrent calls, review queue/expiry, redaction, activity history, locked refusals, and focus preservation. |
| Mac integration | Video capture and recording history, empty Recordings/Runbooks windows, saved-password accessibility behavior, feedback submission, and simulated Siri/linkd quit-sender protection. |

## Performance evidence

These are development measurements on one Mac, not release performance guarantees. Debug synthetic workloads and an earlier packaged stress run measure different things.

| Workload | Observed result |
|---|---|
| Queueing 600 independent files, largest first | 1,055 ms → 12.70 ms to queue and select the first two |
| Searching 1,000 sibling sessions for an absent name | 913 ms → 2.93 ms |
| Stepping through 5,000 terminal search matches | 11 ms → 0.015 ms |
| Progress publication for five transfers | About 2,565 → 50 main-thread updates/s; final byte counts still published |
| Eight terminals, 160 × 24, each with 5,000 short history lines | Model live heap above empty terminals: about 275 MiB → 60.49 MiB; excludes whole-app RSS and resize peaks |
| Session Log, 1,000 connections × 10 command events | JSON generation 836 → 35.9 ms; CSV 93.7 → 17.5 ms; new search about 10 ms, unchanged-query cache hit below 0.01 ms |
| Earlier release-mode stress run | 19/19 phases, including 30 tabs each printing one million lines at about 608,000 lines/s |

Queueing, session search, terminal search, and export timings used three-run medians. Completed/removed transfer retry detail is released; failed items retain it for retry. Connection-history reading was moved out of workspace startup and tested with a mounted view.

## Limits and manual checks

External-host tests intentionally skip when their fixtures are absent. A skipped VPN test is not a failure and is not evidence of a fresh remote-host run. Focus-dependent UI tests may need an isolated rerun without another GUI test stealing focus.

Not yet established by hands-on checks: real kitty image programs such as `kitten icat`, ligatures with a ligature font, the dropdown hotkey on a physical keyboard, the Dock bounce on the bell, browser-panel certificate/sign-in sheets against a real device, and a real Siri request exercising the quit guard. Parser, policy, and simulated-sender tests do not establish those manual behaviors.

The app is ad hoc signed and not notarized. Developer ID signing, notarization, and CI are outside this release's completed validation. See [Data protection](DATA-PROTECTION.md) for storage and redaction limits.
