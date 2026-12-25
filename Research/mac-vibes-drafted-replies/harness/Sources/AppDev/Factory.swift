import Foundation
import KeyVoxStyleRewrite
import KeyVoxVibesAdapters
@MainActor public func makeDev(modelURL: URL) -> (any DictationTextTransforming, () async -> Void) {
    let service = MacLocalRewriteInferenceService(modelURLProvider: { modelURL }, adapterURLProvider: { kind in
        switch kind { case .polished: return KeyVoxVibesAdapterCatalog.url(for: .polished)
                      case .casual: return KeyVoxVibesAdapterCatalog.url(for: .casual) } })
    let t = MacLocalStyleRewriteTextTransformer(inferenceService: service)
    return (t, { await t.releaseResources(reason: "x") })
}
