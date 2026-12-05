import Foundation

/// Resolves which model is actually used.
///
/// Only installed models can be used. If the preferred model is not installed
/// (never chosen, deleted, or still downloading) the built-in default is used,
/// so Verba works from the first launch without any download.
public enum ModelSelection {
    public static func transcription(
        preferred: TranscriptionModelID?,
        isInstalled: (TranscriptionModelID) -> Bool
    ) -> TranscriptionModelID {
        if let preferred, preferred.isBuiltIn || isInstalled(preferred) {
            return preferred
        }
        return .builtInDefault
    }

    public static func cleanup(
        preferred: CleanupModelID?,
        isInstalled: (CleanupModelID) -> Bool
    ) -> CleanupModelID {
        if let preferred, preferred.isBuiltIn || isInstalled(preferred) {
            return preferred
        }
        return .builtInDefault
    }
}
