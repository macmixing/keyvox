import Combine
import Foundation
import KeyVoxCore

/// Keeps loaded speech models in step with the installed model files. Only the active provider
/// holds its model in memory; switching providers loads the other one.
@MainActor
enum SpeechModelReadinessBinding {
    static func bind(
        _ modelReady: some Publisher<Bool, Never>,
        provider: any DictationProvider,
        activeProvider: any DictationProvider
    ) -> AnyCancellable {
        modelReady
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { isReady in
                if isReady {
                    activeProvider.warmup()
                } else {
                    provider.unloadModel()
                }
            }
    }
}
