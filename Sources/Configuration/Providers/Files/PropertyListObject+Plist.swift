#if PropertyList

// Needs full Foundation for NSNumber, NSNull, Data and Date.
import Foundation

import Plist

/// The objects a property list is, in the Swift types that `PropertyListSerialization` gives, read by rule.codes' plist.
@available(Configuration 1.0, *)
enum PropertyListObject {
    static func parsed(_ data: RawSpan) throws -> any Sendable {
        let bytes = data.withUnsafeBytes { buffer in [UInt8](buffer) }
        return object(try Plist.parse(bytes).value)
    }

    private static func object(_ value: Plist.Value) -> any Sendable {
        switch value {
        case .string(let string):
            return string
        case .integer(let integer):
            return NSNumber(value: integer)
        case .real(let double):
            return NSNumber(value: double)
        case .bool(let bool):
            return NSNumber(value: bool)
        case .data(let bytes):
            return Data(bytes)
        case .date(let seconds):
            return Date(timeIntervalSinceReferenceDate: seconds)
        case .array(let array):
            return array.map { object($0) }
        case .dictionary(let members):
            var dictionary: [String: any Sendable] = [:]
            for member in members {
                dictionary[member.key] = object(member.value)
            }
            return dictionary
        case .null:
            return NSNull()
        }
    }
}

#endif
