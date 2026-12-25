#if JSON

// Needs full Foundation for NSNumber and NSNull.
import Foundation

import Byte
import JSON

/// The objects a JSON document is, in the Swift types that `JSONSerialization` gives, read by rule.codes' JSON.
///
/// Numbers and Booleans are `NSNumber` and null is `NSNull`, so that a secrets specifier sees the values it saw before.
@available(Configuration 1.0, *)
enum JSONObject {
    static func parsed(_ data: RawSpan) throws -> any Sendable {
        let bytes = data.withUnsafeBytes { buffer in buffer.map { Byte($0) } }
        return object(try JSON.parse(bytes).value)
    }

    private static func object(_ value: IETF.RFC.`8259`.Value) -> any Sendable {
        switch value {
        case .null:
            return NSNull()
        case .bool(let bool):
            return NSNumber(value: bool)
        case .number(let number):
            switch number.parsed {
            case .integer(let integer): return NSNumber(value: integer)
            case .unsigned(let integer): return NSNumber(value: integer)
            case .float(let double): return NSNumber(value: double)
            }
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
}

#endif
