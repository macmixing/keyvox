import Foundation

/// The PocketTTS files this runtime reads and where they come from: one repository at one revision,
/// shared by every host that installs the engine and by the voice creation tool, so a voice is made
/// with the encoder that belongs to the engine that speaks it. Installation layout and state remain
/// host-owned.
public enum PocketTTSModelSource {
    public static let repositoryID = "FluidInference/pocket-tts-coreml"
    public static let revision = "b51c4854305532b182026259092cc53e4b600f49"

    /// Sample rate of the audio the engine speaks and the voice encoder reads.
    public static let audioSampleRate = PocketTTSConstants.audioSampleRate

    /// Directory of a voice's prompt file in the repository. Each voice's prompt is
    /// `<voice>_audio_prompt.bin` inside it.
    public static let voicePromptDirectory = "constants_bin"

    /// The compiled voice encoder that turns speech into a voice prompt for this engine.
    public static let voiceEncoderModelName = "mimi_encoder"

    /// Frames in each voice prompt in this repository: 10 seconds of speech.
    public static let voicePromptFrameCount = 125
    /// Values in each voice prompt frame.
    public static let voicePromptFrameWidth = PocketTTSConstants.embeddingDimension
    /// Speech samples the voice encoder turns into one voice prompt frame.
    public static let voicePromptFrameSampleCount = PocketTTSConstants.samplesPerFrame
    /// The most frames a voice prompt may have; the engine refuses a longer one.
    public static let maxVoicePromptFrameCount = PocketTTSConstants.maxVoicePromptFrames
    /// Size of each voice prompt file in this repository.
    public static let voicePromptByteCount = Int64(voicePromptFrameCount * voicePromptFrameWidth * MemoryLayout<Float>.size)

    public static func downloadURL(for path: String) -> URL {
        var components = URLComponents(string: "https://huggingface.co/\(repositoryID)/resolve/\(revision)/\(path)")!
        components.queryItems = [URLQueryItem(name: "download", value: "true")]
        return components.url!
    }

    /// The shared engine: the four compiled models and their constants.
    public static let engineFiles: [PocketTTSModelFile] = [
        file("cond_step.mlmodelc/analytics/coremldata.bin", "8e41425950df48be80e3dfd4cff9dc33b0fcd05b1bc97a3dcaa10bbcc86d8c86", 243),
        file("cond_step.mlmodelc/coremldata.bin", "fa2a2c08fd199a50bb5762f9ea0cdd0e5b38673634062c1c955d5b376cb0bfe3", 1_125),
        file("cond_step.mlmodelc/model.mil", "f7ec2e6bcd293aa5aa05a532441c718ebdf6cbaeb08b657438c0f8a46e3416d6", 193_409),
        file("cond_step.mlmodelc/weights/weight.bin", "6378675f49d0e93b9e0536a455c6e43ccd2ca94f63d5e3ebab79af4412f76741", 266_467_520),
        file("constants_bin/bos_emb.bin", "e66fe9dfbbb7d543ed6271144191112364481e1f8e1507e6ab51f412b5348bd4", 128),
        file("constants_bin/manifest.json", "8d37ae6341e0a1b3d11e5a79168bd0f4e224a8ff8f385187ddd13356121ef19b", 5_641),
        file("constants_bin/mimi_init_state/attn0_cache.bin", "30e14955ebf1352266dc2ff8067e68104607e750abb9d3b36582b8af909fcb58", 1_048_576),
        file("constants_bin/mimi_init_state/attn0_end_offset.bin", "df3f619804a92fdb4057192dc43dd748ea778adc52bc498ce80524c014b81119", 4),
        file("constants_bin/mimi_init_state/attn0_offset.bin", "df3f619804a92fdb4057192dc43dd748ea778adc52bc498ce80524c014b81119", 4),
        file("constants_bin/mimi_init_state/attn1_cache.bin", "30e14955ebf1352266dc2ff8067e68104607e750abb9d3b36582b8af909fcb58", 1_048_576),
        file("constants_bin/mimi_init_state/attn1_end_offset.bin", "df3f619804a92fdb4057192dc43dd748ea778adc52bc498ce80524c014b81119", 4),
        file("constants_bin/mimi_init_state/attn1_offset.bin", "df3f619804a92fdb4057192dc43dd748ea778adc52bc498ce80524c014b81119", 4),
        file("constants_bin/mimi_init_state/conv0_first.bin", "e00e5eb9444182f352323374ef4e08ebcb784725fdd4fd612d7730540b3e0c8c", 4),
        file("constants_bin/mimi_init_state/conv0_prev.bin", "f3cc103136423a57975750907ebc1d367e2985ac6338976d4d5a439f50323f4a", 12_288),
        file("constants_bin/mimi_init_state/conv_final_first.bin", "e00e5eb9444182f352323374ef4e08ebcb784725fdd4fd612d7730540b3e0c8c", 4),
        file("constants_bin/mimi_init_state/conv_final_prev.bin", "076a27c79e5ace2a3d47f9dd2e83e4ff6ea8872b3c2218f66c92b89b55f36560", 512),
        file("constants_bin/mimi_init_state/convtr0_partial.bin", "fd9243e1ba57263ed469c3bdbd7ade6ec5254e7ed924a9f5737fa44749933cc0", 6_144),
        file("constants_bin/mimi_init_state/convtr1_partial.bin", "8ce8ba8e726ee8925e6560d86ac35be1097691d1cfac888e6bd20e804ea9eb15", 2_560),
        file("constants_bin/mimi_init_state/convtr2_partial.bin", "5f70bf18a086007016e948b04aed3b82103a36bea41755b6cddfaf10ace3c6ef", 1_024),
        file("constants_bin/mimi_init_state/res0_conv0_first.bin", "e00e5eb9444182f352323374ef4e08ebcb784725fdd4fd612d7730540b3e0c8c", 4),
        file("constants_bin/mimi_init_state/res0_conv0_prev.bin", "e5a00aa9991ac8a5ee3109844d84a55583bd20572ad3ffcd42792f3c36b183ad", 2_048),
        file("constants_bin/mimi_init_state/res0_conv1_first.bin", "e00e5eb9444182f352323374ef4e08ebcb784725fdd4fd612d7730540b3e0c8c", 4),
        file("constants_bin/mimi_init_state/res0_conv1_prev.bin", "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855", 0),
        file("constants_bin/mimi_init_state/res1_conv0_first.bin", "e00e5eb9444182f352323374ef4e08ebcb784725fdd4fd612d7730540b3e0c8c", 4),
        file("constants_bin/mimi_init_state/res1_conv0_prev.bin", "5f70bf18a086007016e948b04aed3b82103a36bea41755b6cddfaf10ace3c6ef", 1_024),
        file("constants_bin/mimi_init_state/res1_conv1_first.bin", "e00e5eb9444182f352323374ef4e08ebcb784725fdd4fd612d7730540b3e0c8c", 4),
        file("constants_bin/mimi_init_state/res1_conv1_prev.bin", "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855", 0),
        file("constants_bin/mimi_init_state/res2_conv0_first.bin", "e00e5eb9444182f352323374ef4e08ebcb784725fdd4fd612d7730540b3e0c8c", 4),
        file("constants_bin/mimi_init_state/res2_conv0_prev.bin", "076a27c79e5ace2a3d47f9dd2e83e4ff6ea8872b3c2218f66c92b89b55f36560", 512),
        file("constants_bin/mimi_init_state/res2_conv1_first.bin", "e00e5eb9444182f352323374ef4e08ebcb784725fdd4fd612d7730540b3e0c8c", 4),
        file("constants_bin/mimi_init_state/res2_conv1_prev.bin", "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855", 0),
        file("constants_bin/mimi_init_state/upsample_partial.bin", "c35020473aed1b4642cd726cad727b63fff2824ad68cedd7ffb73c7cbd890479", 32_768),
        file("constants_bin/text_embed_table.bin", "08100a5e7ac7a90ade31d38d4ec379309c136b2d9c9fa6709b3d3ffc61d751ce", 16_388_096),
        file("constants_bin/tokenizer.model", "d461765ae179566678c93091c5fa6f2984c31bbe990bf1aa62d92c64d91bc3f6", 59_339),
        file("flow_decoder.mlmodelc/analytics/coremldata.bin", "0149fcce10827c010e495557f287d427f4235a735622edbf09ab5da84c7e1de9", 243),
        file("flow_decoder.mlmodelc/coremldata.bin", "dc3b49a3f933a737b72e23f1fa9d57d9103a9bffe00ca998011d3ee223c10042", 436),
        file("flow_decoder.mlmodelc/model.mil", "d0b1294bda7c66d0d0b6d6ddeb52ea250fe3f3227d8e756aab4955bbeffeec04", 46_123),
        file("flow_decoder.mlmodelc/weights/weight.bin", "9fa32f175b149cbf002d19eb8f72c4421b091ca8bead3c5d2687696966b5d9ca", 39_039_872),
        file("flowlm_step.mlmodelc/analytics/coremldata.bin", "fa1ec42ed08d675b9c5b29875604cfc16e9a0a47b3ad84809680ecfefc35e524", 243),
        file("flowlm_step.mlmodelc/coremldata.bin", "c6f29215ac1a668598e3a98254836cc2f12710f9e39a0a2f782b91128f31b8f9", 1_190),
        file("flowlm_step.mlmodelc/model.mil", "49d553c368ea31720de157267bd34efcdc4cb5530a23ed192e40a8334ff84f6b", 209_706),
        file("flowlm_step.mlmodelc/weights/weight.bin", "7e52a33521c2e98d1399729636733c7371a8f29c365ac66162b9eeaa43c3d1ff", 304_368_384),
        file("mimi_decoder_v2.mlmodelc/analytics/coremldata.bin", "c44d6b8a6c67ea276094eedbc2f5aa8348da4f5f0f65a9b1f51a43b9b9c34d6b", 243),
        file("mimi_decoder_v2.mlmodelc/coremldata.bin", "8cea4e57551a1fc12e67e1e683593bec371b8eda43c84e9bdedbeede04deae78", 1_840),
        file("mimi_decoder_v2.mlmodelc/metadata.json", "36a539e70950ce5e1d9242dc53e115f3f02308caa17fd04df136ae01f6a2f68d", 17_939),
        file("mimi_decoder_v2.mlmodelc/model.mil", "5542d46e8f82087d6720ed33ef9117a17b4d514d38a44a3ec2c53edf1f512e90", 106_347),
        file("mimi_decoder_v2.mlmodelc/weights/weight.bin", "6eafaad7bad7fbe02f32805b5c38590a0b1cf5374e2894f4816f59b87b35f625", 41_244_992),
    ]

    /// The voice encoder. Encoding a catalog voice's source recording with it gives back that
    /// voice's shipped prompt, which is how the voice creation tool checks it.
    public static let voiceEncoderFiles: [PocketTTSModelFile] = [
        file("mimi_encoder.mlmodelc/analytics/coremldata.bin", "2a988bbb13a4def26551000104951060686984c549f8bff4a56a38094d6d2829", 243),
        file("mimi_encoder.mlmodelc/coremldata.bin", "85d8ff9e2879d15c60fe0426147373c628eda0c517b6b7f85c6e35292f6a0880", 396),
        file("mimi_encoder.mlmodelc/metadata.json", "11771fc2a7c7fb6c3b8b421362729e8c9b57e0682213ba350be6e7e9440a8eb5", 2_480),
        file("mimi_encoder.mlmodelc/model.mil", "7d1cedbb410089da7651756a1eceafb09d384ea7d31ddb540ec4b997cca0cf58", 92_219),
        file("mimi_encoder.mlmodelc/weights/weight.bin", "f1b85120d97529b62e947b72658be7a3002070828bd5b6b9fed78ea484b6290c", 72_574_528),
    ]

    private static func file(_ path: String, _ sha256: String, _ byteCount: Int64) -> PocketTTSModelFile {
        PocketTTSModelFile(path: path, sha256: sha256, byteCount: byteCount)
    }
}
