import AppKit
import VerbaCore

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var settingsWindowController: SettingsWindowController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = MainMenu.make()
        guard !AppEnvironment.isRunningUnitTests else { return }
        if !UserDefaults.standard.bool(forKey: DefaultsKey.hasLaunchedBefore) {
            UserDefaults.standard.set(true, forKey: DefaultsKey.hasLaunchedBefore)
            showSettings()
        }
    }

    /// Called when Verba is launched again while it is already running
    /// (Spotlight, Finder, Dock). Since Verba has no menu bar icon this is the
    /// way to reach the settings.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showSettings()
        return false
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    @objc func showSettings() {
        let controller = settingsWindowController ?? SettingsWindowController()
        settingsWindowController = controller
        controller.show()
    }
}

enum DefaultsKey {
    static let hasLaunchedBefore = "hasLaunchedBefore"
}
