import Foundation

enum ModelBackgroundArtifactPhase: String, Codable, Sendable {
    case pending
    case downloading
    case downloaded
    case failed
}

enum ModelBackgroundFinalizationState: String, Codable, Sendable {
    case awaitingDownloads
    case pending
    case inProgress
    case failed
}

struct ModelBackgroundArtifactState: Codable, Sendable {
    var phase: ModelBackgroundArtifactPhase
    var taskIdentifier: Int?
    var completedBytes: Int64
    var expectedBytes: Int64?
    var errorMessage: String?
    var updatedAt: Date

    init(
        phase: ModelBackgroundArtifactPhase = .pending,
        taskIdentifier: Int? = nil,
        completedBytes: Int64 = 0,
        expectedBytes: Int64? = nil,
        errorMessage: String? = nil,
        updatedAt: Date = .now
    ) {
        self.phase = phase
        self.taskIdentifier = taskIdentifier
        self.completedBytes = completedBytes
        self.expectedBytes = expectedBytes
        self.errorMessage = errorMessage
        self.updatedAt = updatedAt
    }

    var isDownloaded: Bool {
        phase == .downloaded
    }

    var isActive: Bool {
        phase == .downloading
    }
}

struct ModelBackgroundDownloadJob: Codable, Sendable {
    var id: UUID
    var modelID: DictationModelID
    var artifactStatesByRelativePath: [String: ModelBackgroundArtifactState]
    var highestObservedDownloadProgressFraction: Double
    var finalizationState: ModelBackgroundFinalizationState
    var lastErrorMessage: String?
    /// Whether an install that fails its integrity check downloads everything again on its own. Set once a file
    /// was continued, as its parts may not belong together, and never for the download that replaces a damaged one.
    var redownloadsWhenDamaged: Bool?
    var updatedAt: Date

    init(
        id: UUID = UUID(),
        modelID: DictationModelID,
        artifactStatesByRelativePath: [String: ModelBackgroundArtifactState]? = nil,
        highestObservedDownloadProgressFraction: Double = 0,
        finalizationState: ModelBackgroundFinalizationState = .awaitingDownloads,
        lastErrorMessage: String? = nil,
        redownloadsWhenDamaged: Bool? = nil,
        updatedAt: Date = .now
    ) {
        self.id = id
        self.modelID = modelID
        if let artifactStatesByRelativePath {
            self.artifactStatesByRelativePath = artifactStatesByRelativePath
        } else {
            self.artifactStatesByRelativePath = Dictionary(
                uniqueKeysWithValues: DictationModelCatalog.descriptor(for: modelID).artifacts.map { artifact in
                    (artifact.relativePath, ModelBackgroundArtifactState())
                }
            )
        }
        self.highestObservedDownloadProgressFraction = highestObservedDownloadProgressFraction
        self.finalizationState = finalizationState
        self.lastErrorMessage = lastErrorMessage
        self.redownloadsWhenDamaged = redownloadsWhenDamaged
        self.updatedAt = updatedAt
    }

    mutating func touch() {
        updatedAt = .now
    }

    func artifactState(for relativePath: String) -> ModelBackgroundArtifactState {
        artifactStatesByRelativePath[relativePath] ?? .init()
    }

    mutating func setArtifactState(
        _ state: ModelBackgroundArtifactState,
        for relativePath: String
    ) {
        let previousProgress = downloadProgressFraction
        artifactStatesByRelativePath[relativePath] = state
        highestObservedDownloadProgressFraction = max(
            highestObservedDownloadProgressFraction,
            max(previousProgress, calculatedDownloadProgressFraction)
        )
        touch()
    }

    /// Bytes recorded for an artifact that starts from its beginning again are gone, and so is the progress they made.
    mutating func restartProgress(for relativePath: String, completedBytes: Int64) {
        artifactStatesByRelativePath[relativePath, default: .init()].completedBytes = completedBytes
        highestObservedDownloadProgressFraction = calculatedDownloadProgressFraction
        touch()
    }

    var downloadProgressFraction: Double {
        max(highestObservedDownloadProgressFraction, calculatedDownloadProgressFraction)
    }

    private var calculatedDownloadProgressFraction: Double {
        let descriptor = DictationModelCatalog.descriptor(for: modelID)
        let expectedBytes = descriptor.artifacts.reduce(into: Int64(0)) { total, artifact in
            let state = artifactState(for: artifact.relativePath)
            total += max(state.expectedBytes ?? artifact.progressTotalBytes, artifact.progressTotalBytes)
        }

        guard expectedBytes > 0 else { return 0 }

        let completedBytes = descriptor.artifacts.reduce(into: Int64(0)) { total, artifact in
            let state = artifactState(for: artifact.relativePath)
            let artifactExpected = max(state.expectedBytes ?? artifact.progressTotalBytes, artifact.progressTotalBytes)
            total += min(state.completedBytes, artifactExpected)
        }

        return min(max(Double(completedBytes) / Double(expectedBytes), 0), 1)
    }

    var hasActiveDownload: Bool {
        artifactStatesByRelativePath.values.contains(where: \.isActive)
    }

    var isReadyForFinalization: Bool {
        let descriptor = DictationModelCatalog.descriptor(for: modelID)
        return descriptor.artifacts.allSatisfy { artifactState(for: $0.relativePath).isDownloaded }
    }
}
