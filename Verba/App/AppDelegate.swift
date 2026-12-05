import AppKit
import KeyboardShortcuts
import VerbaCore

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var settingsWindowController: SettingsWindowController?
    private lazy var services = AppServices()
    private lazy var barController = BarController(services: services)

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = MainMenu.make()
        guard !AppEnvironment.isRunningUnitTests else { return }

        // Left over from the temporary design picker (removed).
        UserDefaults.standard.removeObject(forKey: "barFocusStyle")
        services.startHistoryMaintenance()
        barController.onOpenSettings = { [weak self] in self?.showSettings() }
        KeyboardShortcuts.onKeyDown(for: .toggleDictation) { [weak self] in
            self?.barController.hotkeyPressed()
        }
        if !AppEnvironment.isUITesting, !UserDefaults.standard.bool(forKey: DefaultsKey.hasLaunchedBefore) {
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

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        let models = services.models
        Task {
            await models.unloadAll()
            NSApp.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    @objc func showSettings() {
        let controller = settingsWindowController ?? SettingsWindowController(services: services)
        settingsWindowController = controller
        controller.show()
    }
}

enum DefaultsKey {
    static let hasLaunchedBefore = "hasLaunchedBefore"
}
