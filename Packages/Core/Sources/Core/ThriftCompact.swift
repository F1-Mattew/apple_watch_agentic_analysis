import Foundation

/// Minimal Thrift compact protocol writer, enough for Parquet metadata.
struct ThriftCompact {
    enum FieldType: UInt8 {
        case i32 = 5, i64 = 6, binary = 8, list = 9, structure = 12
    }

    private(set) var data = Data()
    private var lastField: [Int16] = [0]

    mutating func varint(_ value: UInt64) {
        var v = value
        while v >= 0x80 {
            data.append(UInt8(v & 0x7F) | 0x80)
            v >>= 7
        }
        data.append(UInt8(v))
    }

    mutating func zigzag(_ value: Int64) {
        varint(UInt64(bitPattern: (value << 1) ^ (value >> 63)))
    }

    mutating func fieldHeader(_ id: Int16, _ type: FieldType) {
        let delta = id - lastField[lastField.count - 1]
        if delta > 0 && delta <= 15 {
            data.append(UInt8(delta) << 4 | type.rawValue)
        } else {
            data.append(type.rawValue)
            zigzag(Int64(id))
        }
        lastField[lastField.count - 1] = id
    }

    mutating func i32(_ id: Int16, _ value: Int32) {
        fieldHeader(id, .i32)
        zigzag(Int64(value))
    }

    mutating func i64(_ id: Int16, _ value: Int64) {
        fieldHeader(id, .i64)
        zigzag(value)
    }

    mutating func string(_ id: Int16, _ value: String) {
        fieldHeader(id, .binary)
        rawString(value)
    }

    /// A string inside a list (no field header).
    mutating func rawString(_ value: String) {
        let bytes = Array(value.utf8)
        varint(UInt64(bytes.count))
        data.append(contentsOf: bytes)
    }

    mutating func listHeader(_ id: Int16, _ elementType: FieldType, count: Int) {
        fieldHeader(id, .list)
        if count < 15 {
            data.append(UInt8(count) << 4 | elementType.rawValue)
        } else {
            data.append(0xF0 | elementType.rawValue)
            varint(UInt64(count))
        }
    }

    /// Struct as a field.
    mutating func beginStruct(_ id: Int16) {
        fieldHeader(id, .structure)
        beginListStruct()
    }

    /// Struct as a list element.
    mutating func beginListStruct() {
        lastField.append(0)
    }

    mutating func endStruct() {
        data.append(0)
        lastField.removeLast()
    }

    /// End of the top-level struct.
    mutating func stop() {
        data.append(0)
    }
}
