import Foundation

/// Writes a Parquet file of DOUBLE columns.
/// One row group, one plain uncompressed page per column. Readable by pandas, pyarrow, DuckDB.
public enum ParquetWriter {
    public struct Column {
        public var name: String
        public var values: [Double]

        public init(name: String, values: [Double]) {
            self.name = name
            self.values = values
        }
    }

    public static func encode(_ columns: [Column]) -> Data {
        let rows = columns.first?.values.count ?? 0
        precondition(columns.allSatisfy { $0.values.count == rows }, "Columns must have the same length")

        var file = Data("PAR1".utf8)
        var chunks: [(name: String, offset: Int64, size: Int64)] = []

        for column in columns {
            let values = column.values.withUnsafeBytes { Data($0) }
            var header = ThriftCompact()
            header.i32(1, 0)                         // DATA_PAGE
            header.i32(2, Int32(values.count))       // uncompressed size
            header.i32(3, Int32(values.count))       // compressed size
            header.beginStruct(5)                    // DataPageHeader
            header.i32(1, Int32(rows))               // num values
            header.i32(2, 0)                         // PLAIN
            header.i32(3, 3)                         // RLE (unused, required column)
            header.i32(4, 3)
            header.endStruct()
            header.stop()

            let offset = Int64(file.count)
            file.append(header.data)
            file.append(values)
            chunks.append((column.name, offset, Int64(header.data.count + values.count)))
        }

        var meta = ThriftCompact()
        meta.i32(1, 1)                               // version
        meta.listHeader(2, .structure, count: columns.count + 1)
        meta.beginListStruct()                       // root schema element
        meta.string(4, "schema")
        meta.i32(5, Int32(columns.count))
        meta.endStruct()
        for column in columns {
            meta.beginListStruct()
            meta.i32(1, 5)                           // DOUBLE
            meta.i32(3, 0)                           // REQUIRED
            meta.string(4, column.name)
            meta.endStruct()
        }
        meta.i64(3, Int64(rows))
        meta.listHeader(4, .structure, count: 1)     // one row group
        meta.beginListStruct()
        meta.listHeader(1, .structure, count: chunks.count)
        for chunk in chunks {
            meta.beginListStruct()                   // ColumnChunk
            meta.i64(2, chunk.offset)
            meta.beginStruct(3)                      // ColumnMetaData
            meta.i32(1, 5)                           // DOUBLE
            meta.listHeader(2, .i32, count: 1)
            meta.zigzag(0)                           // PLAIN
            meta.listHeader(3, .binary, count: 1)
            meta.rawString(chunk.name)
            meta.i32(4, 0)                           // UNCOMPRESSED
            meta.i64(5, Int64(rows))
            meta.i64(6, chunk.size)
            meta.i64(7, chunk.size)
            meta.i64(9, chunk.offset)
            meta.endStruct()
            meta.endStruct()
        }
        meta.i64(2, chunks.reduce(0) { $0 + $1.size })
        meta.i64(3, Int64(rows))
        meta.endStruct()
        meta.string(6, "agentic-watch")
        meta.stop()

        file.append(meta.data)
        file.appendLE(UInt32(meta.data.count))
        file.append(Data("PAR1".utf8))
        return file
    }
}
