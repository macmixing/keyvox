@preconcurrency import CoreML
import Foundation

enum PocketTTSInferenceTypes {
    struct MimiState {
        var tensors: [String: MLMultiArray]
    }

    enum MimiOutput {
        static let audio = "var_821"
        static let stateMappings: [(input: String, output: String)] = [
            ("upsample_partial", "var_82"),
            ("attn0_cache", "var_262"),
            ("attn0_offset", "var_840"),
            ("attn0_end_offset", "new_end_offset_1"),
            ("attn1_cache", "var_479"),
            ("attn1_offset", "var_843"),
            ("attn1_end_offset", "new_end_offset"),
            ("conv0_prev", "var_607"),
            ("conv0_first", "conv0_first"),
            ("convtr0_partial", "var_634"),
            ("res0_conv0_prev", "var_660"),
            ("res0_conv0_first", "res0_conv0_first"),
            ("res0_conv1_prev", "res0_conv1_prev"),
            ("res0_conv1_first", "res0_conv1_first"),
            ("convtr1_partial", "var_700"),
            ("res1_conv0_prev", "var_726"),
            ("res1_conv0_first", "res1_conv0_first"),
            ("res1_conv1_prev", "res1_conv1_prev"),
            ("res1_conv1_first", "res1_conv1_first"),
            ("convtr2_partial", "var_766"),
            ("res2_conv0_prev", "var_792"),
            ("res2_conv0_first", "res2_conv0_first"),
            ("res2_conv1_prev", "res2_conv1_prev"),
            ("res2_conv1_first", "res2_conv1_first"),
            ("conv_final_prev", "var_824"),
            ("conv_final_first", "conv_final_first"),
        ]
    }
}
