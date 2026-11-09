import Foundation

/// 最小 ZIP 写入器（STORE，无压缩）。JPEG/PNG 本身已压缩，够用。
enum SimpleZip {
    static func write(entries: [(path: String, data: Data)], to url: URL) throws {
        var localChunks: [Data] = []
        var centralChunks: [Data] = []
        var offset: UInt32 = 0

        for entry in entries {
            let nameData = Data(entry.path.utf8)
            let crc = crc32(entry.data)
            let size = UInt32(entry.data.count)

            var local = Data()
            local.appendUInt32(0x04034b50) // local file header
            local.appendUInt16(20)         // version needed
            local.appendUInt16(0)          // flags
            local.appendUInt16(0)          // method = store
            local.appendUInt16(0)          // time
            local.appendUInt16(0)          // date
            local.appendUInt32(crc)
            local.appendUInt32(size)
            local.appendUInt32(size)
            local.appendUInt16(UInt16(nameData.count))
            local.appendUInt16(0)          // extra
            local.append(nameData)
            local.append(entry.data)

            var central = Data()
            central.appendUInt32(0x02014b50) // central directory
            central.appendUInt16(20)         // version made by
            central.appendUInt16(20)         // version needed
            central.appendUInt16(0)
            central.appendUInt16(0)
            central.appendUInt16(0)
            central.appendUInt16(0)
            central.appendUInt32(crc)
            central.appendUInt32(size)
            central.appendUInt32(size)
            central.appendUInt16(UInt16(nameData.count))
            central.appendUInt16(0)
            central.appendUInt16(0) // comment
            central.appendUInt16(0) // disk
            central.appendUInt16(0) // int attrs
            central.appendUInt32(0) // ext attrs
            central.appendUInt32(offset)
            central.append(nameData)

            localChunks.append(local)
            centralChunks.append(central)
            offset += UInt32(local.count)
        }

        var output = Data()
        localChunks.forEach { output.append($0) }
        let centralStart = UInt32(output.count)
        centralChunks.forEach { output.append($0) }
        let centralSize = UInt32(output.count) - centralStart

        var end = Data()
        end.appendUInt32(0x06054b50)
        end.appendUInt16(0)
        end.appendUInt16(0)
        end.appendUInt16(UInt16(entries.count))
        end.appendUInt16(UInt16(entries.count))
        end.appendUInt32(centralSize)
        end.appendUInt32(centralStart)
        end.appendUInt16(0)
        output.append(end)

        try output.write(to: url, options: .atomic)
    }

    // MARK: - CRC32

    private static let crcTable: [UInt32] = {
        (0..<256).map { i -> UInt32 in
            var c = UInt32(i)
            for _ in 0..<8 {
                c = (c & 1) != 0 ? (0xedb88320 ^ (c >> 1)) : (c >> 1)
            }
            return c
        }
    }()

    private static func crc32(_ data: Data) -> UInt32 {
        var crc: UInt32 = 0xffffffff
        for byte in data {
            let idx = Int((crc ^ UInt32(byte)) & 0xff)
            crc = crcTable[idx] ^ (crc >> 8)
        }
        return crc ^ 0xffffffff
    }
}

private extension Data {
    mutating func appendUInt16(_ value: UInt16) {
        var v = value.littleEndian
        Swift.withUnsafeBytes(of: &v) { append(contentsOf: $0) }
    }

    mutating func appendUInt32(_ value: UInt32) {
        var v = value.littleEndian
        Swift.withUnsafeBytes(of: &v) { append(contentsOf: $0) }
    }
}
