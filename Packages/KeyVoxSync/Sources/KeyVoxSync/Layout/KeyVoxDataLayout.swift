import CoreData
import Foundation

/// The one KeyVox data layout every platform uses, loaded once from the versioned model in this
/// package. Every container that opens a KeyVox database shares this one model, so each record
/// class belongs to exactly one entity description.
public enum KeyVoxDataLayout {
    static let modelName = "KeyVoxData"

    /// The layout version this build understands. It goes up by one with each new model version.
    /// Every record stores the version it was last written with, and this build reads only records
    /// at or below it, so an older app never sees, and so never overwrites, a record a newer app
    /// wrote.
    public static let version: Int64 = 1

    /// Loaded once and never changed after loading.
    nonisolated(unsafe) static let model: NSManagedObjectModel? = Bundle.module
        .url(forResource: modelName, withExtension: "momd")
        .flatMap(NSManagedObjectModel.init(contentsOf:))
}
