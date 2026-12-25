import Byte
import IETF_RFC_4648

/// Base64 by RFC 4648, over rule.codes' coder.
enum Base64 {
    static func decoded(_ text: String) -> [UInt8]? {
        IETF.RFC.`4648`.Base64.decode(text).map { bytes in bytes.map(\.underlying) }
    }

    static func encoded(_ bytes: some Collection<UInt8>) -> String {
        var text = ""
        IETF.RFC.`4648`.Base64.encode(bytes.map { Byte($0) }, into: &text)
        return text
    }
}
