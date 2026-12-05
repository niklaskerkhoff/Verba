import AppKit

// Verba uses the AppKit life cycle: it is a background (accessory) app without
// any menu bar extra or Dock icon. All windows are created on demand.
let delegate = AppDelegate()
let application = NSApplication.shared
application.delegate = delegate
application.setActivationPolicy(.accessory)
application.run()
