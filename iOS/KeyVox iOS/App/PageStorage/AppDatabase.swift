import Foundation
import KeyVoxSync

/// The app's one KeyVox database, shared by Scratch and Clips. It opens the database in the App
/// Group the first time a store needs it and starts iCloud sync on it then, so nothing opens until
/// the app comes to the front.
final class AppDatabase {
    enum OpenError: Error {
        case appGroupUnavailable
    }

    private let storeURL: () -> URL?
    private let syncsWithICloud: Bool
    private var database: KeyVoxDatabase?
    private var iCloudSync: ICloudSync?

    init(
        storeURL: @escaping () -> URL? = { SharedPaths.containerURL().map(KeyVoxDatabase.storeURL(in:)) },
        syncsWithICloud: Bool = true
    ) {
        self.storeURL = storeURL
        self.syncsWithICloud = syncsWithICloud
    }

    func open() throws -> KeyVoxDatabase {
        if let database {
            return database
        }
        guard let url = storeURL() else { throw OpenError.appGroupUnavailable }
        let database = try KeyVoxDatabase(storeURL: url)
        self.database = database
        if syncsWithICloud {
            let iCloudSync = ICloudSync(storeURL: url)
            iCloudSync.start()
            self.iCloudSync = iCloudSync
        }
        return database
    }
}
