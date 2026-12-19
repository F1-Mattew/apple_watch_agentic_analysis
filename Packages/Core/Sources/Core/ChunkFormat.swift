import Foundation

/// Binary chunk file, little endian.
///
/// Header (16 bytes):
///   "AWSC" | version u8 | kind u8 | valueType u8 | fieldCount u8 | chunkStart f64
/// Then one record per sample:
///   dt f32 (seconds since chunkStart) | values (f32 or f64 each)
public enum ChunkFormat {
    static let magic: [UInt8] = Array("AWSC".utf8)
    static let version: UInt8 = 1
    public static let headerSize = 16

    public static func header(kind: SensorKind, chunkStart: Double) -> Data {
        var data = Data(magic)
        data.append(version)
        data.append(kind.code)
        data.append(kind.valueType.rawValue)
        data.append(UInt8(kind.fields.count))
        data.appendLE(chunkStart.bitPattern)
        return data
    }

    public static func recordSize(for kind: SensorKind) -> Int {
        4 + kind.fields.count * kind.valueType.byteCount
    }

    /// Appends one record. Missing values are written as NaN.
    public static func appendRecord(_ sample: Sample, kind: SensorKind, chunkStart: Double, to data: inout Data) {
        data.appendLE(Float(sample.time - chunkStart).bitPattern)
        for i in 0..<kind.fields.count {
            let value = i < sample.values.count ? sample.values[i] : .nan
            switch kind.valueType {
            case .float32: data.appendLE(Float(value).bitPattern)
            case .float64: data.appendLE(value.bitPattern)
            }
        }
    }

    public enum DecodeError: Error {
        case badHeader
    }

    /// Reads a whole chunk file back into samples.
    public static func decode(_ data: Data) throws -> (kind: SensorKind, samples: [Sample]) {
        let bytes = [UInt8](data)
        guard bytes.count >= headerSize,
              Array(bytes[0..<4]) == magic,
              bytes[4] == version,
              let kind = SensorKind(code: bytes[5]),
              Int(bytes[7]) == kind.fields.count
        else { throw DecodeError.badHeader }

        let chunkStart = Double(bitPattern: bytes.readLE(at: 8))
        let size = recordSize(for: kind)
        var samples: [Sample] = []
        var offset = headerSize
        // A partial last record (app killed mid-write) is ignored.
        while offset + size <= bytes.count {
            let dt = Float(bitPattern: bytes.readLE(at: offset))
            var values: [Double] = []
            var p = offset + 4
            for _ in kind.fields {
                switch kind.valueType {
                case .float32:
                    values.append(Double(Float(bitPattern: bytes.readLE(at: p))))
                case .float64:
                    values.append(Double(bitPattern: bytes.readLE(at: p)))
                }
                p += kind.valueType.byteCount
            }
            samples.append(Sample(time: chunkStart + Double(dt), values: values))
            offset += size
        }
        return (kind, samples)
    }
}

extension Data {
    mutating func appendLE<T: FixedWidthInteger>(_ value: T) {
        var le = value.littleEndian
        Swift.withUnsafeBytes(of: &le) { append(contentsOf: $0) }
    }
}

extension Array where Element == UInt8 {
    func readLE<T: FixedWidthInteger>(at offset: Int) -> T {
        var value: T = 0
        for i in 0..<MemoryLayout<T>.size {
            value |= T(self[offset + i]) << (8 * i)
        }
        return value
    }
}
