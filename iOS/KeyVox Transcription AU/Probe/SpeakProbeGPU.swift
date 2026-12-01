import Foundation
import Metal

/// TEMPORARY experiment: submits one compute pass to the GPU and reports whether it ran.
enum SpeakProbeGPU {
    private static let source = """
    #include <metal_stdlib>
    using namespace metal;
    kernel void probe(device float *values [[buffer(0)]], uint id [[thread_position_in_grid]]) {
        float value = values[id];
        for (int index = 0; index < 512; index++) { value = value * 1.0001f + 0.5f; }
        values[id] = value;
    }
    """

    private static let setup: (MTLDevice, MTLCommandQueue, MTLComputePipelineState)? = {
        guard let device = MTLCreateSystemDefaultDevice(),
              let queue = device.makeCommandQueue(),
              let library = try? device.makeLibrary(source: source, options: nil),
              let function = library.makeFunction(name: "probe"),
              let pipeline = try? device.makeComputePipelineState(function: function) else {
            return nil
        }
        return (device, queue, pipeline)
    }()

    private static let lock = NSLock()

    static func run() -> String {
        lock.lock()
        defer { lock.unlock() }
        guard let (device, queue, pipeline) = setup else { return "gpu=unavailable" }
        let count = 1 << 20
        guard let buffer = device.makeBuffer(length: count * MemoryLayout<Float>.stride, options: .storageModeShared),
              let commandBuffer = queue.makeCommandBuffer(),
              let encoder = commandBuffer.makeComputeCommandEncoder() else {
            return "gpu=encodeFailed"
        }
        encoder.setComputePipelineState(pipeline)
        encoder.setBuffer(buffer, offset: 0, index: 0)
        encoder.dispatchThreads(
            MTLSize(width: count, height: 1, depth: 1),
            threadsPerThreadgroup: MTLSize(width: pipeline.maxTotalThreadsPerThreadgroup, height: 1, depth: 1)
        )
        encoder.endEncoding()
        let start = CFAbsoluteTimeGetCurrent()
        commandBuffer.commit()
        commandBuffer.waitUntilCompleted()
        let wallMilliseconds = (CFAbsoluteTimeGetCurrent() - start) * 1000
        guard commandBuffer.status == .completed else {
            let error = commandBuffer.error.map { error -> String in
                let nsError = error as NSError
                return "\(nsError.domain)#\(nsError.code) \(nsError.localizedDescription)"
            } ?? "nil"
            return "gpu=FAILED status=\(commandBuffer.status.rawValue) wallMs=\(String(format: "%.1f", wallMilliseconds)) error=\(error)"
        }
        let gpuMilliseconds = (commandBuffer.gpuEndTime - commandBuffer.gpuStartTime) * 1000
        return "gpu=ok wallMs=\(String(format: "%.1f", wallMilliseconds)) gpuMs=\(String(format: "%.1f", gpuMilliseconds))"
    }
}
