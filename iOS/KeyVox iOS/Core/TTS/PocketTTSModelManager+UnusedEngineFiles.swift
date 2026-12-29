import Foundation

extension PocketTTSModelManager {
    /// Deletes the engine folders an earlier version installed and this one no longer reads. The
    /// engine stays installed, so nothing downloads again.
    func removeUnusedEngineFiles() {
        // An install that is not finished still checks every file it downloaded, also once its
        // manifest is written.
        guard backgroundDownloadCoordinator.loadJob()?.target != .sharedModel,
              let modelDirectoryURL = SharedPaths.pocketTTSModelDirectoryURL(fileManager: fileManager),
              let manifestURL = assetLocator.sharedModelManifestURL(),
              let manifest = assetLocator.readManifest(from: manifestURL),
              let installedURLs = try? fileManager.contentsOfDirectory(
                at: modelDirectoryURL,
                includingPropertiesForKeys: nil,
                options: [.skipsHiddenFiles]
              ) else {
            return
        }

        let usedNames = Set(
            PocketTTSModelCatalog.sharedModelDescriptor.artifacts.compactMap { Self.engineItemName(in: $0.relativePath) }
        )
        let unusedURLs = installedURLs.filter { usedNames.contains($0.lastPathComponent) == false }
        guard unusedURLs.isEmpty == false else { return }

        // The manifest goes first: stopped halfway, the engine still counts as installed, and the
        // folders are found again at the next start.
        do {
            try Self.writeManifest(
                PocketTTSInstallManifest(
                    version: manifest.version,
                    installedAt: manifest.installedAt,
                    sourceRepository: manifest.sourceRepository,
                    artifactSizesByRelativePath: manifest.artifactSizesByRelativePath.filter { relativePath, _ in
                        Self.engineItemName(in: relativePath).map(usedNames.contains) ?? true
                    }
                ),
                to: manifestURL.deletingLastPathComponent()
            )
        } catch {
            Self.log("Keeping unused engine files; the install manifest could not be updated: \(error.localizedDescription)")
            return
        }

        for unusedURL in unusedURLs {
            Self.log("Removing unused engine files \(unusedURL.lastPathComponent).")
            try? fileManager.removeItem(at: unusedURL)
        }
    }

    /// The name directly inside the engine's directory that an artifact path leads through.
    private static func engineItemName(in relativePath: String) -> String? {
        relativePath.split(separator: "/").dropFirst().first.map(String.init)
    }
}
