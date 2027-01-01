import CoreGraphics
import Foundation
import SceneKit
import simd

/// A model as scripts/looks/inn3d.py writes it: one deflated mesh with one atlas, and the places its flames burn at.
struct Inn3DModel {
    let geometry: SCNGeometry
    let flames: [SIMD3<Float>]
    let low: SIMD3<Float>, span: SIMD3<Float>

    init?(packed: Data) {
        guard let data = try? (packed as NSData).decompressed(using: .zlib) as Data, data.count > 36 else { return nil }
        func count(_ at: Int) -> Int { Int(data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: at, as: UInt32.self) }) }
        func number(_ at: Int) -> Float { data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: at, as: Float.self) } }
        let vertices = count(0), indices = count(4), fires = count(8)
        low = SIMD3(number(12), number(16), number(20))
        span = SIMD3(number(24), number(28), number(32))
        flames = (0..<fires).map { SIMD3(number(36 + $0 * 12), number(40 + $0 * 12), number(44 + $0 * 12)) }
        let start = 36 + fires * 12, stride = 24
        guard data.count == start + vertices * stride + indices * 2 else { return nil }
        // Place 3, normal 3, tangent 4, uv 2.
        var rows = [Float](repeating: 0, count: vertices * 12)
        let low = low, span = span
        data.withUnsafeBytes { raw in
            for vertex in 0..<vertices {
                let at = start + vertex * stride, to = vertex * 12
                for axis in 0..<3 { rows[to + axis] = low[axis] + span[axis] * Float(raw.loadUnaligned(fromByteOffset: at + axis * 2, as: UInt16.self)) / 65535 }
                for value in 0..<7 { rows[to + 3 + value] = Float(raw.loadUnaligned(fromByteOffset: at + 6 + value * 2, as: Int16.self)) / 32767 }
                for value in 0..<2 { rows[to + 10 + value] = Float(raw.loadUnaligned(fromByteOffset: at + 20 + value * 2, as: UInt16.self)) / 65535 }
            }
        }
        let bytes = rows.withUnsafeBytes { Data($0) }
        func source(_ semantic: SCNGeometrySource.Semantic, _ parts: Int, _ from: Int) -> SCNGeometrySource {
            SCNGeometrySource(data: bytes, semantic: semantic, vectorCount: vertices, usesFloatComponents: true, componentsPerVector: parts, bytesPerComponent: 4, dataOffset: from * 4, dataStride: 48)
        }
        let element = SCNGeometryElement(data: data.subdata(in: (start + vertices * stride)..<data.count), primitiveType: .triangles, primitiveCount: indices / 3, bytesPerIndex: 2)
        geometry = SCNGeometry(sources: [source(.vertex, 3, 0), source(.normal, 3, 3), source(.tangent, 4, 6), source(.texcoord, 2, 10)], elements: [element])
    }
}
