import Foundation

extension PocketTTSModelManager {
    /// Deletes the installed files of voices the app no longer offers, so they stop taking space and
    /// the keyboard no longer finds them.
    func removeFilesOfRemovedVoices() {
        guard let voicesDirectoryURL = SharedPaths.pocketTTSVoiceDirectoryURL(fileManager: fileManager),
              let voiceFolderURLs = try? fileManager.contentsOfDirectory(
                at: voicesDirectoryURL,
                includingPropertiesForKeys: nil,
                options: [.skipsHiddenFiles]
              ) else {
            return
        }

        for folderURL in voiceFolderURLs
        where folderURL.hasDirectoryPath && AppSettingsStore.TTSVoice(rawValue: folderURL.lastPathComponent) == nil {
            Self.log("Removing the files of removed voice \(folderURL.lastPathComponent).")
            try? fileManager.removeItem(at: folderURL)
        }
    }
}
