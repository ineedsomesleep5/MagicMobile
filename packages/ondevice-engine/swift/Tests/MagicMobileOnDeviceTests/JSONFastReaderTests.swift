import Foundation
import Testing
@testable import MagicMobileOnDevice

/// The fast reader may leave a text to JSONDecoder, but what it does answer must be what JSONDecoder reads.
struct JSONFastReaderTests {
    private func slow(_ data: Data) -> JSONValue? { try? JSONDecoder().decode(JSONValue.self, from: data) }

    private static let texts = [
        "1", "-1", "0", "-0", "01", "-", "1.0", "1.5", "1e2", "-1.25E-3", "123456789012345678", "1234567890123456789",
        "9223372036854775807", "9223372036854775808", "99999999999999999999", "1.", "1e", "\"a\"", "\"\\u00e9\"",
        "\"\\ud83d\\ude00\"", "\"\\ud83d\"", "\"\\ude00\"", "\"\\x\"", "\"a\nb\"", "\"é😀\"", "{}", "[]", "[1,]", "[,1]",
        "{\"a\":1,}", "{\"a\":1,\"a\":2}", "{\"a\" : [1 , 2 ] }", " [1] ", "[1] x", "tru", "true", "truex", "null", "nul", "{a:1}",
        "{\"\":null}", "\"\\/\\b\\f\\n\\r\\t\\\"\\\\\"", "[1 2]", "\"", "{\"a\"", "", "  ", "[-]", "[1.5,2,\"x\",true,null,{\"k\":[]}]",
        "\"\\u0000\"", "[0.1,1E400]", "{\"\\u00e9\":1,\"e\\u0301\":2}"
    ]

    @Test(arguments: texts) func readsAsTheDecoderDoes(_ text: String) {
        for whole in [text, "[\(text),7]"] {
            let data = Data(whole.utf8)
            if let fast = JSONFastReader.read(data) { #expect(fast == slow(data), "\(whole)") }
        }
    }

    @Test func answersForAnOrdinaryReply() throws {
        let data = Data(#"{"ok":true,"result":{"revision":12,"text":"Draw {T}: \"Go\"\n","list":[1,-2,null,{"é":"😀"}]}}"#.utf8)
        #expect(JSONFastReader.read(data) != nil)
        #expect(try JSONValue.decode(data) == slow(data))
    }

    @Test func leavesBrokenTextToTheDecoder() {
        for bytes: [UInt8] in [[0x22, 0xFF, 0x22], [0x22, 0xC3, 0x22], [0x22, 0xED, 0xA0, 0x80, 0x22]] {
            #expect(JSONFastReader.read(Data(bytes)) == nil)
        }
        let deep = String(repeating: "[", count: 70) + String(repeating: "]", count: 70)
        #expect(JSONFastReader.read(Data(deep.utf8)) == nil)
        #expect(throws: (any Error).self) { try JSONValue.decode(Data(deep.utf8)) }
    }

    /// Whatever damage a text takes, the two never disagree.
    @Test func agreesOnDamagedText() {
        let text = Data(#"{"a":[1,2.5,"x\u0041\n",true,null,{"b":-7}],"c":"é"}"#.utf8)
        var random = SystemRandomNumberGenerator()
        for _ in 0..<20_000 {
            var data = text
            data[Int.random(in: 0..<data.count, using: &random)] = UInt8.random(in: 0...255, using: &random)
            if let fast = JSONFastReader.read(data) { #expect(fast == slow(data), "\(String(decoding: data, as: UTF8.self))") }
        }
    }

    @Test func looseDataReadsBack() throws {
        let value = JSONValue.object(["a\"\\\n\u{1}é😀": .array([.number(0.1), .number(1e-7), .number(5e20), .number(-3.25),
                                                               .integer(.min), .integer(.max), .null, .bool(true), .string("")])])
        #expect(try JSONValue.decode(value.looseData()) == value)
    }
}
