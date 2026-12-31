import Foundation

/// Reads an engine reply straight into `JSONValue`, several times faster than `JSONDecoder` (which tries every type on every
/// value and tracks a path for each). It answers only for plain, well-formed JSON; anything else is nil and goes to
/// `JSONDecoder`, so what is accepted, and every error, stays exactly the same.
struct JSONFastReader {
    private let bytes: UnsafeBufferPointer<UInt8>
    private var at = 0

    static func read(_ data: Data) -> JSONValue? {
        data.withUnsafeBytes { raw -> JSONValue? in
            var reader = JSONFastReader(bytes: raw.bindMemory(to: UInt8.self))
            guard let value = reader.value(depth: 0) else { return nil }
            reader.space()
            return reader.at == reader.bytes.count ? value : nil
        }
    }

    private init(bytes: UnsafeBufferPointer<UInt8>) { self.bytes = bytes }

    private mutating func space() {
        while at < bytes.count, bytes[at] == 0x20 || bytes[at] == 0x0A || bytes[at] == 0x0D || bytes[at] == 0x09 { at += 1 }
    }
    private mutating func take(_ byte: UInt8) -> Bool {
        space()
        guard at < bytes.count, bytes[at] == byte else { return false }
        at += 1
        return true
    }
    private mutating func word(_ word: StaticString) -> Bool {
        guard bytes.count - at >= word.utf8CodeUnitCount else { return false }
        for offset in 0..<word.utf8CodeUnitCount where bytes[at + offset] != word.utf8Start[offset] { return false }
        at += word.utf8CodeUnitCount
        return true
    }

    private mutating func value(depth: Int) -> JSONValue? {
        space()
        // Deeper than `validated` allows: the slow way says so in its own words.
        guard depth <= 64, at < bytes.count else { return nil }
        switch bytes[at] {
        case UInt8(ascii: "\""): return string().map(JSONValue.string)
        case UInt8(ascii: "{"):
            at += 1
            var object: [String: JSONValue] = [:]
            if take(UInt8(ascii: "}")) { return .object(object) }
            repeat {
                space()
                guard at < bytes.count, bytes[at] == UInt8(ascii: "\""), let key = string(), take(UInt8(ascii: ":")),
                      let value = value(depth: depth + 1), object.updateValue(value, forKey: key) == nil else { return nil }
            } while take(UInt8(ascii: ","))
            return take(UInt8(ascii: "}")) ? .object(object) : nil
        case UInt8(ascii: "["):
            at += 1
            var array: [JSONValue] = []
            if take(UInt8(ascii: "]")) { return .array(array) }
            repeat {
                guard let value = value(depth: depth + 1) else { return nil }
                array.append(value)
            } while take(UInt8(ascii: ","))
            return take(UInt8(ascii: "]")) ? .array(array) : nil
        case UInt8(ascii: "t"): return word("true") ? .bool(true) : nil
        case UInt8(ascii: "f"): return word("false") ? .bool(false) : nil
        case UInt8(ascii: "n"): return word("null") ? .null : nil
        default: return number()
        }
    }

    /// Whole numbers of up to 18 digits. Fractions, exponents and larger numbers are rare and left to `JSONDecoder`, whose
    /// rounding they keep.
    private mutating func number() -> JSONValue? {
        let start = at, negative = bytes[at] == UInt8(ascii: "-")
        if negative { at += 1 }
        let first = at
        var total: Int64 = 0
        while at < bytes.count, bytes[at] >= 0x30, bytes[at] <= 0x39, at - first < 19 {
            total = total &* 10 &+ Int64(bytes[at] - 0x30)
            at += 1
        }
        let digits = at - first
        guard digits > 0, digits <= 18, digits == 1 || bytes[first] != 0x30 else { return nil }
        if at < bytes.count, bytes[at] == UInt8(ascii: ".") || bytes[at] | 0x20 == UInt8(ascii: "e") {
            while at < bytes.count, bytes[at] != UInt8(ascii: ","), bytes[at] != UInt8(ascii: "}"), bytes[at] != UInt8(ascii: "]"),
                  bytes[at] > 0x20 { at += 1 }
            return try? JSONDecoder().decode(JSONValue.self, from: Data(bytes[start..<at]))
        }
        // "-0" is a double to JSONDecoder's integer reading in some releases: let it decide.
        if negative, total == 0 { return nil }
        return .integer(negative ? -total : total)
    }

    private mutating func string() -> String? {
        at += 1
        let start = at
        var ascii = true
        while at < bytes.count {
            let byte = bytes[at]
            if byte == UInt8(ascii: "\"") {
                let text = plain(start, at, ascii: ascii)
                at += 1
                return text
            }
            if byte == UInt8(ascii: "\\") { return escaped(from: start) }
            if byte < 0x20 { return nil }
            if byte >= 0x80 { ascii = false }
            at += 1
        }
        return nil
    }

    private func plain(_ start: Int, _ end: Int, ascii: Bool) -> String? {
        let slice = UnsafeBufferPointer(rebasing: bytes[start..<end])
        let text = String(decoding: slice, as: UTF8.self)
        // Broken UTF-8 comes back repaired: only then are the bytes different.
        guard ascii || text.utf8.elementsEqual(slice) else { return nil }
        return text
    }

    /// A string with escapes: copied once, decoded byte by byte.
    private mutating func escaped(from start: Int) -> String? {
        var out = Array(bytes[start..<at])
        while at < bytes.count {
            let byte = bytes[at]
            at += 1
            if byte == UInt8(ascii: "\"") {
                let text = String(decoding: out, as: UTF8.self)
                return text.utf8.elementsEqual(out) ? text : nil
            }
            guard byte == UInt8(ascii: "\\") else {
                if byte < 0x20 { return nil }
                out.append(byte)
                continue
            }
            guard at < bytes.count else { return nil }
            let escape = bytes[at]
            at += 1
            switch escape {
            case UInt8(ascii: "\""), UInt8(ascii: "\\"), UInt8(ascii: "/"): out.append(escape)
            case UInt8(ascii: "n"): out.append(0x0A)
            case UInt8(ascii: "t"): out.append(0x09)
            case UInt8(ascii: "r"): out.append(0x0D)
            case UInt8(ascii: "b"): out.append(0x08)
            case UInt8(ascii: "f"): out.append(0x0C)
            case UInt8(ascii: "u"):
                guard var scalar = hex() else { return nil }
                if scalar >= 0xD800, scalar < 0xDC00 {
                    guard at + 1 < bytes.count, bytes[at] == UInt8(ascii: "\\"), bytes[at + 1] == UInt8(ascii: "u") else { return nil }
                    at += 2
                    guard let low = hex(), low >= 0xDC00, low < 0xE000 else { return nil }
                    scalar = 0x10000 + (scalar - 0xD800) << 10 + (low - 0xDC00)
                }
                guard let character = Unicode.Scalar(scalar) else { return nil }
                out.append(contentsOf: Array(String(character).utf8))
            default: return nil
            }
        }
        return nil
    }

    private mutating func hex() -> UInt32? {
        guard at + 4 <= bytes.count else { return nil }
        var result: UInt32 = 0
        for _ in 0..<4 {
            let byte = bytes[at]
            at += 1
            switch byte {
            case 0x30...0x39: result = result << 4 | UInt32(byte - 0x30)
            case 0x41...0x46: result = result << 4 | UInt32(byte - 0x37)
            case 0x61...0x66: result = result << 4 | UInt32(byte - 0x57)
            default: return nil
            }
        }
        return result
    }
}

extension JSONValue {
    /// The value as JSON for a decoder in the same app: keys in no order and nothing checked, several times faster than
    /// `encoded()`. Never for the engine or another player, who are sent sorted, checked bytes.
    public func looseData() -> Data {
        var out: [UInt8] = []
        out.reserveCapacity(32 * 1024)
        write(to: &out)
        return Data(out)
    }

    private func write(to out: inout [UInt8]) {
        switch self {
        case .null: out.append(contentsOf: "null".utf8)
        case .bool(let value): out.append(contentsOf: (value ? "true" : "false").utf8)
        case .integer(let value): out.append(contentsOf: String(value).utf8)
        // No JSON number says infinity or not-a-number; `decode` never makes one.
        case .number(let value): out.append(contentsOf: (value.isFinite ? "\(value)" : "null").utf8)
        case .string(let value): Self.write(value, to: &out)
        case .array(let values):
            out.append(UInt8(ascii: "["))
            for (index, value) in values.enumerated() {
                if index > 0 { out.append(UInt8(ascii: ",")) }
                value.write(to: &out)
            }
            out.append(UInt8(ascii: "]"))
        case .object(let values):
            out.append(UInt8(ascii: "{"))
            var first = true
            for (key, value) in values {
                if !first { out.append(UInt8(ascii: ",")) }
                first = false
                Self.write(key, to: &out)
                out.append(UInt8(ascii: ":"))
                value.write(to: &out)
            }
            out.append(UInt8(ascii: "}"))
        }
    }

    private static func write(_ text: String, to out: inout [UInt8]) {
        out.append(UInt8(ascii: "\""))
        for byte in text.utf8 {
            switch byte {
            case UInt8(ascii: "\""), UInt8(ascii: "\\"): out.append(UInt8(ascii: "\\")); out.append(byte)
            case 0..<0x20:
                let digits = Array("0123456789abcdef".utf8)
                out.append(contentsOf: "\\u00".utf8)
                out.append(digits[Int(byte >> 4)]); out.append(digits[Int(byte & 15)])
            default: out.append(byte)
            }
        }
        out.append(UInt8(ascii: "\""))
    }
}
