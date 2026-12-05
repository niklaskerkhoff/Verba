import AppKit
import SwiftUI

/// Hosts the settings window. While it is open Verba switches to the regular
/// activation policy so that it has a Dock icon and appears in Cmd-Tab; when
/// it closes Verba goes back to being a background (accessory) app.
final class SettingsWindowController: NSWindowController, NSWindowDelegate {
    init(services: AppServices) {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 640, height: 480),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = String(localized: "Verba Settings")
        window.identifier = NSUserInterfaceItemIdentifier("settings")
        window.contentViewController = NSHostingController(rootView: SettingsView(services: services))
        window.setContentSize(NSSize(width: 640, height: 480))
        window.isReleasedWhenClosed = false
        window.center()
        super.init(window: window)
        window.delegate = self
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func show() {
        NSApp.setActivationPolicy(.regular)
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate()
    }

    func windowWillClose(_ notification: Notification) {
        // Defer so the window is gone before the Dock icon disappears.
        DispatchQueue.main.async {
            NSApp.setActivationPolicy(.accessory)
        }
    }
}
