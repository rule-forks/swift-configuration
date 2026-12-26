#if JSON

    internal import Byte
    import Foundation
    internal import JSON

    enum JSONObject {
    }

    extension JSONObject {

        static func parse(_ text: [UInt8]) throws -> any Sendable {
            let mark: [UInt8] = [0xEF, 0xBB, 0xBF]
            let content = text.starts(with: mark) ? text.dropFirst(mark.count) : text[...]
            return object(try JSON.Decode.parse(content.map(Byte.init(bitPattern:))))
        }

        private static func object(_ value: IETF.RFC.`8259`.Value) -> any Sendable {
            switch value {
            case .null:
                return NSNull()

            case .bool(let bool):
                return NSNumber(value: bool)

            case .number(let number):
                return object(number)

            case .string(let string):
                return string

            case .array(let array):
                return array.map { object($0) }

            case .object(let members):
                var dictionary: [String: any Sendable] = [:]
                for member in members {
                    dictionary[member.key] = object(member.value)
                }
                return dictionary
            }
        }

        private static func object(_ number: IETF.RFC.`8259`.Number) -> NSNumber {
            let text = number.original.string
            if text.utf8.contains(where: { $0 == UInt8(ascii: ".") || $0 == UInt8(ascii: "e") || $0 == UInt8(ascii: "E") }) {
                return NSNumber(value: number.double)
            }
            if let int = Int(text) { return NSNumber(value: int) }
            if let unsigned = UInt64(text) { return NSNumber(value: unsigned) }
            return NSDecimalNumber(string: text)
        }
    }

#endif
