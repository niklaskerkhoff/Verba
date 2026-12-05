# Progress

Status of the autonomous implementation of Verba. Updated after every step so
that a restarted session can continue where the previous one stopped.

| Milestone | Branch | Status |
|-----------|--------|--------|
| M0 project base | `m0-project-base` | done |
| M1 bar, hotkey, recording, text-field detection | `m1-bar-recording` | done |
| M2 transcription and output | `m2-transcription-output` | done |
| M3 live preview | `m3-live-preview` | done |
| M4 cleanup | `m4-cleanup` | done |
| M5 model selection | `m5-model-selection` | done |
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

## M1 bar, hotkey, recording, text-field detection

- Global hotkey (KeyboardShortcuts, default Control-Option-Space) opens a
  non-activating `NSPanel` at the bottom center of the screen with SwiftUI
  content on Liquid Glass (`glassEffect`).
- The frontmost app and its focused Accessibility element are captured before
  the bar appears; `TextFieldClassifier` decides whether it is a text input.
- Recording starts immediately (AVAudioEngine → 16 kHz mono AAC `.m4a`) into
  `History/<id>/audio.m4a`; a waveform shows the input level.
- Esc cancels; the audio and whatever transcript exists stay in the history
  (`entry.json` with status `cancelled`).
- Tests (`swift test` in `VerbaCore`): classifier with mock AX data, history
  store and retention purge, audio conversion from a fixture file, session
  cancel. App tests: key mapping of the panel.

## M2 transcription and output

- `VerbaEngines` target with WhisperKit (argmax-oss-swift 1.1.1, product
  `WhisperKit`). Models download into `Application Support/Verba(-Debug)/Models/WhisperKit`.
- Enter flow: Enter stops recording → shimmer while transcribing → editable
  result → Enter inserts (pasteboard + Cmd-V) or, without a text field, saves a
  note. Cmd-Shift-Enter saves a note at any time. Esc cancels.
- Split button (Insert / Save as Note), "No text field active" hint with a
  mouse-only "Insert anyway" button.
- Notes: `Verba yyyy-MM-dd HH.mm.txt`, never overwritten (suffix ` (2)`),
  written to the Desktop (Release) or `Verba-Debug/Notes` (Debug).
- Tests: full session flow with fakes, notes, pasteboard save/restore on
  private pasteboards, Whisper tiny on German and English fixtures.
- `VerbaTestHost` app (native field, WKWebView textarea, read-only text view)
  and UI tests (`VerbaUITests`). **Not run**: the screen was locked and UI
  Automation Mode needs a one-time authentication on this Mac. They compile
  (`build-for-testing`).

## M3 live preview

- `AppleSpeechLivePreview`: the recorded 16 kHz buffers are streamed into a
  `SpeechAnalyzer` with a `SpeechTranscriber` (volatile results); the bar
  shows the latest words while recording and keeps the preview (shimmering)
  while the final transcription runs.
- `AppleSpeechTranscriber`: "Apple Speech" as a final transcription model
  (built in, works without any download). It is the default when no Whisper
  model is installed.
- Tests: Apple Speech on German/English fixtures, live preview fed from a
  fixture file, session shows preview then replaces it with the result.

## M4 cleanup

- `CleanupPrompt`: rules (fillers, grammar, repetitions, self-corrections, no
  rephrasing, dictated instructions are never executed), formatting by target
  app (Mail → email layout, Slack/Messages/Terminal → compact), language hint,
  few-shot examples. `postprocess` strips quotes/tags/fences/trailing spaces.
- `SafetyNet`: word-level LCS diff ignoring case, punctuation, formatting and
  fillers; too many added or removed words → raw transcript.
- `GuardedCleaner`: post-processing + safety net + fallback to the raw
  transcript on any error (dictation never fails because of cleanup).
- `FoundationModelsCleaner` (Apple Intelligence, permissive content
  transformation guardrails, greedy) and `LlamaCleaner` (llama.cpp via
  llama.swift 3.1.1, Metal, greedy, chat template of the model).
- Local model: **Qwen3 4B Instruct 2507, Q4_K_M** (2.5 GB, unsloth GGUF,
  SHA-256 verified after download).
- Tests: safety net and prompt unit tests; 9 example sentences run against
  Apple Intelligence and Qwen3 4B (both pass, ~0.5 s per sentence on this Mac).

## M5 model selection

- Settings → Models lists the curated models (transcription: Whisper Large v3
  Turbo (recommended), Whisper Small, Apple Speech; cleanup: Apple
  Intelligence, Qwen3 4B, Off) with download, progress/cancel, checkmark and
  delete. Nothing downloads without a click.
- The same lists appear in popovers behind two glass chips below the bar.
- Only installed models are selectable; a model finished downloading becomes
  the selected one. Without downloads: Apple Speech + Apple Intelligence (or
  Off if Apple Intelligence is unavailable).
- `BarSnapshotTests` render the bar in its phases to PNG when
  `VERBA_RENDER_SNAPSHOTS` is set (offscreen; the glass background is not
  rendered there). Used to check the layout without a screen.
