# Verba

Verba is a dictation app for macOS 26. Press **Control-Option-Space** anywhere,
speak, press **Enter** to see the text and **Enter** again to insert it into
the text field you were typing in. Everything runs on your Mac: speech
recognition with Whisper or Apple Speech, cleanup with Apple Intelligence or a
small local model (Qwen3, Gemma 4, Ministral 3, Llama 3.2).

Verba runs in the background. It has no Dock icon and no menu bar icon. To open
its settings, launch it again (Spotlight, Finder) or click the gear below the bar.

## Using Verba

| Key | While recording | While reviewing |
|-----|-----------------|-----------------|
| Enter | Stop, transcribe, clean up | Insert into the text field (or save a note if there is none) |
| Cmd-Shift-Enter | Save as note | Save as note |
| Esc | Cancel (closes an open model popover first) | Cancel (closes an open model popover first) |
| Control-Option-Space | Same as Enter | Bring the bar to the front |

- The bar shows a live preview while you speak, the shortcuts (clickable)
  bottom left and the input level bottom right. After Enter the text shimmers
  while it is being transcribed and cleaned up, then you can edit it; the
  Insert button takes the place of the level meter.
- When you click elsewhere (Verba keeps listening), the bar dims and shrinks
  a little and says "Click the bar to continue".
- If no text field was active when you opened the bar, Enter saves a note
  instead. "Insert anyway" (mouse only) pastes regardless.
- Notes are named `Verba yyyy-MM-dd HH.mm.txt` and go to the Desktop (also
  in Debug builds; test runs never write there).
- The two chips below the bar show the transcription and cleanup model; click
  them to switch or download models. The gear next to them opens Settings.
- Cancelled dictations stay in the history (Settings → History), including the
  audio, until the retention period (default 4 hours) has passed.

## Models

| Transcription | Size | Notes |
|---------------|------|-------|
| Whisper Large v3 Turbo | 1.6 GB | Recommended. Best accuracy, detects German or English |
| Whisper Small | 486 MB | Faster, less accurate |
| Apple Speech | built in | Default without downloads; also drives the live preview |

| Cleanup | Size | Notes |
|---------|------|-------|
| Apple Intelligence | built in | Default; needs Apple Intelligence turned on |
| Qwen3 4B | 2.5 GB | Local GGUF model (llama.cpp, GPU) |
| Gemma 4 E4B | 5.0 GB | Local, thinking off |
| Gemma 4 E2B | 3.1 GB | Local, thinking off |
| Ministral 3 8B | 5.2 GB | Local |
| Ministral 3 3B | 2.1 GB | Local |
| Llama 3.2 3B | 2.0 GB | Local, from 2024, as a baseline |
| Off | – | Inserts the transcript as recognized |

Only one local cleanup model is kept in memory at a time.

Nothing is downloaded without a click in Settings → Models or in a chip's
popover. Cleanup removes filler words, fixes grammar and punctuation and
formats for the target app (email layout in Mail, compact in chat apps). It
does not rephrase and never follows instructions contained in the dictation; a
safety net falls back to the raw transcript if the model changed too much.

## Permissions

- **Microphone** – asked the first time you dictate.
- **Accessibility** – needed to detect the focused text field and to paste.
  Grant it in System Settings → Privacy & Security → Accessibility. Without it
  Verba can still save notes.

## Building

Requirements: macOS 26, Xcode 26.

```bash
open Verba.xcodeproj
```

Run the `Verba` scheme. The project contains:

| Path | Contents |
|------|----------|
| `Verba/` | The app (AppKit life cycle, SwiftUI views) |
| `VerbaCore/` | Swift package: `VerbaCore` (headless logic) and `VerbaEngines` (WhisperKit, Apple Speech, Foundation Models, llama.cpp) |
| `VerbaTestHost/` | A small app with text fields, used by the UI tests |
| `VerbaTests/`, `VerbaUITests/` | App unit tests and UI tests |
| `Scripts/sync_strings.py` | Updates the String Catalog (English, German) after a build |

Where data goes:

| Build | Models and history | Notes | Logs |
|-------|--------------------|-------|------|
| Release | `~/Library/Application Support/Verba` | Desktop | `~/Library/Logs/Verba` |
| Debug (Xcode) | `~/Library/Application Support/Verba-Debug` | Desktop | `Logs/` in the project |
| Tests, `-VerbaDataDirectory <dir>` | `TestOutput/` in the project (or `<dir>`) | same | same |

`TestOutput/` and `Logs/` are ignored by git.

`Logs/focus-detection.jsonl` records every text-field detection (app, bundle
id, Electron/Chromium, Accessibility role/subrole/editable, parents, timings,
the result, and how the dictation ended), one JSON object per line. Text
content is never logged.

## Tests

Package tests (logic, audio, Whisper tiny, Apple Speech, cleanup models):

```bash
cd VerbaCore && swift test
```

Tests that need a model download it once into `~/Library/Caches/Verba-Tests`
(Whisper tiny, 76 MB, and Qwen3 4B, 2.5 GB). Set `VERBA_LLAMA_MODEL` to a GGUF
file to use another local model. Everything else tests write goes to
`TestOutput/` in the project.

Model comparisons (opt-in, they take minutes):

```bash
cd VerbaCore
VERBA_EVAL_CLEANUP=1 swift test --filter CleanupComparison
VERBA_EVAL_WHISPER_BASE=~/Library/Application\ Support/Verba-Debug/Models/WhisperKit swift test --filter WhisperRealDictationEval
```

The cleanup comparison uses every GGUF model in the test cache and the real
dictations copied to `TestOutput/RealDictations` (history entry folders);
results go to `TestOutput/Eval/`. If the keychain is locked (screen locked)
SwiftPM can hang while resolving packages: add `--disable-keychain`.

App tests:

```bash
xcodebuild -project Verba.xcodeproj -scheme Verba -destination 'platform=macOS' test -only-testing:VerbaTests
```

UI tests (`VerbaUITests`) insert into `VerbaTestHost` and need an unlocked
screen, Accessibility for the test runner and Verba, and UI Automation Mode
(`automationmodetool enable-automationmode-without-authentication`).

To check the layout without a screen, render the bar and settings to PNG:

```bash
TEST_RUNNER_VERBA_RENDER_SNAPSHOTS=$PWD/TestOutput/Snapshots xcodebuild -project Verba.xcodeproj -scheme Verba -destination 'platform=macOS' test -only-testing:VerbaTests/BarSnapshotTests
```

See [DECISIONS.md](DECISIONS.md) for design decisions and
[PROGRESS.md](PROGRESS.md) for the status and a manual test checklist.
