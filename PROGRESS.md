# Progress

Status of the autonomous implementation of Verba. Updated after every step so
that a restarted session can continue where the previous one stopped.

| Milestone | Branch | Status |
|-----------|--------|--------|
| M0 project base | `m0-project-base` | done |
| M1 bar, hotkey, recording, text-field detection | `m1-bar-recording` | not started |
| M2 transcription and output | `m2-transcription-output` | not started |
| M3 live preview | `m3-live-preview` | not started |
| M4 cleanup | `m4-cleanup` | not started |
| M5 model selection | `m5-model-selection` | not started |
| M6 settings window and history | `m6-settings-history` | not started |

## M0 project base

- `.gitignore`, `xcuserdata` untracked, SwiftData template removed.
- App Sandbox off, Hardened Runtime on with the audio-input entitlement,
  deployment target macOS 26.0, Swift 6 language mode.
- Background app: `LSUIElement`, AppKit life cycle (`main.swift`), accessory
  activation policy. No menu bar extra, no Dock icon.
- Settings window opens on first launch and when Verba is launched again while
  running (`applicationShouldHandleReopen`). While it is open Verba uses the
  regular activation policy (Dock icon, Cmd-Tab).
- Local Swift package `VerbaCore` (headless logic, tested with `swift test`).
- String Catalog with English and German; `Scripts/sync_strings.py` keeps it in
  sync with the code.
