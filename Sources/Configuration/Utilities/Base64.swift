internal import Byte
internal import IETF_RFC_4648

enum Base64 {
}

extension Base64 {

    static func decode(_ text: String) -> [UInt8]? {
        IETF.RFC.`4648`.Base64.decode(
            text,
            strictness: .init(rejectWhitespace: true, rejectNonzeroTrailingBits: false)
        )?.map(\.bitPattern)
    }

    static func encode(_ bytes: [UInt8]) -> String {
        String.base64(bytes.lazy.map(Byte.init(bitPattern:)))
    }
}
