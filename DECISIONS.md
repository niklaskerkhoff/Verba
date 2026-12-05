# Decisions

Decisions made during the autonomous implementation, with reasons.

## Project setup

- **AppKit life cycle instead of SwiftUI `App`.** Verba has no main window and
  no menu bar extra. A SwiftUI `App` needs at least one scene, and the implicit
  `Settings` scene/menu would conflict with the custom settings window whose
  activation policy switching we control. `main.swift` + `AppDelegate` keeps
  this explicit. SwiftUI is used for all views.
- **Local Swift package `VerbaCore`.** Most logic (history, notes, text-field
  classification, cleanup prompt and safety net, pasteboard handling, the
  dictation state machine) lives in a package so it can be tested headless with
  `swift test`, without launching the app as a test host.
- **String Catalog sync script.** `xcodebuild` extracts strings but does not
  update `Localizable.xcstrings` (only the Xcode IDE does).
  `Scripts/sync_strings.py` rebuilds the catalog from the extracted strings and
  `Scripts/translations_de.json`. German texts can also be edited in Xcode.
- **Shared UserDefaults between Debug and Release.** Both use the same bundle
  id, so preferences (hotkey, selected models) are shared. Data on disk
  (models, history, notes) is separated (`Verba-Debug`).
