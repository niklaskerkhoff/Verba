import Foundation

/// File system locations used by Verba.
///
/// Every location is injectable so that Debug builds and tests never touch
/// the production data (or the Desktop).
public struct VerbaPaths: Sendable, Equatable {
    /// Root directory for app data (models, history).
    public var root: URL
    /// Directory where notes (`.txt` files) are written.
    public var notesDirectory: URL

    public init(root: URL, notesDirectory: URL) {
        self.root = root
        self.notesDirectory = notesDirectory
    }

    public var modelsDirectory: URL { root.appending(path: "Models", directoryHint: .isDirectory) }
    public var historyDirectory: URL { root.appending(path: "History", directoryHint: .isDirectory) }

    private static var applicationSupport: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
    }

    /// Production layout: data in `~/Library/Application Support/Verba`, notes on the Desktop.
    public static var production: VerbaPaths {
        let desktop = FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask)[0]
        return VerbaPaths(
            root: applicationSupport.appending(path: "Verba", directoryHint: .isDirectory),
            notesDirectory: desktop
        )
    }

    /// Debug layout: everything in `~/Library/Application Support/Verba-Debug`, notes included.
    public static var debug: VerbaPaths {
        let root = applicationSupport.appending(path: "Verba-Debug", directoryHint: .isDirectory)
        return VerbaPaths(root: root, notesDirectory: root.appending(path: "Notes", directoryHint: .isDirectory))
    }

    /// A self-contained layout below `directory`, used by tests.
    public static func temporary(in directory: URL) -> VerbaPaths {
        VerbaPaths(root: directory, notesDirectory: directory.appending(path: "Notes", directoryHint: .isDirectory))
    }
}
