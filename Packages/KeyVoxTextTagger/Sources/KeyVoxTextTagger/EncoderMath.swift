import Foundation
import CTextTaggerMath
#if canImport(Accelerate)
import Accelerate
#endif

typealias Vector = UnsafeMutablePointer<Float>

struct EncoderMath {
    let weights: TensorWeightFile
    let bytes: UnsafeRawBufferPointer

    func half(_ offset: Int) -> HalfValues {
        HalfValues(bits: (bytes.baseAddress! + offset).assumingMemoryBound(to: UInt16.self))
    }

    func linear(_ w: LinearWeight, _ x: UnsafePointer<Float>, _ y: Vector, _ count: Int) {
        let raw = bytes.baseAddress!
        let matrix = (raw + w.offset).assumingMemoryBound(to: Int8.self)
        let scales = (raw + w.scales).assumingMemoryBound(to: UInt16.self)
        let n = Int32(w.rows), k = Int32(w.columns)
        #if canImport(Accelerate)
        // Unpack whole rows into the same cache-sized workspace as the C backend.
        let tile = (Int(KV_TILE_FLOATS) / w.columns) & ~7
        for base in stride(from: 0, to: w.rows, by: tile) {
            let rows = Int32(min(w.rows-base, tile))
            kv_unpack(matrix+base*w.columns, scales+base, weights.scratch, rows, k)
            cblas_sgemm(CblasRowMajor, CblasNoTrans, CblasTrans, Int32(count), rows, k,
                        1, x, k, weights.scratch, k, 0, y+base, n)
        }
        #else
        kv_linear(x, matrix, scales, y, weights.scratch, Int32(count), n, k)
        #endif
    }

    func product(_ a: Vector, _ b: Vector, _ result: Vector, count: Int, transpose: Bool) {
        let d = Int32(weights.width), size = Int32(weights.width / weights.heads)
        let m = Int32(count), n = transpose ? m : size, k = transpose ? size : m
        let lda = transpose ? d : m, ldc = transpose ? m : d
        let scale: Float = transpose ? 1 / sqrtf(Float(size)) : 1
        #if canImport(Accelerate)
        cblas_sgemm(CblasRowMajor, CblasNoTrans, transpose ? CblasTrans : CblasNoTrans,
                    m, n, k, scale, a, lda, b, d, 0, result, ldc)
        #else
        kv_product(a, b, result, m, n, k, lda, d, ldc, transpose ? 1 : 0, scale)
        #endif
    }

    func normalize(_ x: Vector, _ y: Vector, _ offset: Int, _ count: Int) {
        let scale = half(offset), d = weights.width
        for row in 0..<count {
            let base = row*d
            var sum: Float = 0
            for i in base..<(base+d) { sum += x[i] * x[i] }
            let factor = 1 / sqrtf(sum / Float(d) + 1e-5)
            for j in 0..<d { y[base+j] = x[base+j] * factor * Float(scale[j]) }
        }
    }

    func rotate(_ x: Vector, _ angles: Vector, _ count: Int) {
        let size = weights.width / weights.heads
        for row in 0..<count {
            for head in 0..<weights.heads {
                let v = x + row*weights.width + head*size
                for i in stride(from: 0, to: size, by: 2) {
                    let cos = angles[row*size+i], sin = angles[row*size+i+1]
                    let a = v[i], b = v[i+1]
                    v[i] = a*cos - b*sin
                    v[i+1] = a*sin + b*cos
                }
            }
        }
    }

    static func swiglu(_ gate: Vector, _ up: Vector, _ count: Int) {
        for i in 0..<count { gate[i] = gate[i] / (1 + expf(-gate[i])) * up[i] }
    }

    static func softmax(_ row: Vector, _ count: Int) {
        var peak = row[0], total: Float = 0
        for i in 1..<count { peak = max(peak, row[i]) }
        for i in 0..<count {
            row[i] = expf(row[i] - peak)
            total += row[i]
        }
        for i in 0..<count { row[i] /= total }
    }
}
