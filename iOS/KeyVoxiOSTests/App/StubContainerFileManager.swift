import Foundation

final class StubContainerFileManager: FileManager {
    private let stubContainerURL: URL?

    init(containerURL: URL?) {
        self.stubContainerURL = containerURL
        super.init()
    }

    override func containerURL(forSecurityApplicationGroupIdentifier groupIdentifier: String) -> URL? {
        stubContainerURL
    }
}
