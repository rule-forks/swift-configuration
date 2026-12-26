// ===----------------------------------------------------------------------===//
//
// This source file is part of the SwiftConfiguration open source project
//
// Copyright (c) 2026 rule.codes and the SwiftConfiguration project authors
// Licensed under Apache License v2.0
//
// See LICENSE.txt for license information
// See CONTRIBUTORS.txt for the list of SwiftConfiguration project authors
//
// SPDX-License-Identifier: Apache-2.0
//
// ===----------------------------------------------------------------------===//

#if PropertyList

    import Foundation
    internal import Plist

    enum PropertyListObject {
    }

    extension PropertyListObject {

        static func parse(_ bytes: [UInt8]) throws -> Any {
            object(try Plist.parse(anyMinorVersion(bytes)).value, keepsFirst: bytes.starts(with: "bplist".utf8))
        }

        private static func anyMinorVersion(_ bytes: [UInt8]) -> [UInt8] {
            guard bytes.count >= 8, bytes.starts(with: "bplist0".utf8) else { return bytes }
            var result = bytes
            result[7] = UInt8(ascii: "0")
            return result
        }

        private static func object(_ value: Plist.Value, keepsFirst: Bool) -> Any {
            switch value {
            case .null:
                return NSNull()

            case .bool(let bool):
                #if canImport(Darwin)
                    return NSNumber(value: bool)
                #else
                    return bool
                #endif

            case .integer(let integer):
                if let int = Int(exactly: integer) { return NSNumber(value: int) }
                return NSNumber(value: UInt64(truncatingIfNeeded: integer))

            case .real(let real):
                return NSNumber(value: real)

            case .string(let string):
                return string

            case .data(let bytes):
                #if canImport(Darwin)
                    return NSData(data: Data(bytes))
                #else
                    return Data(bytes)
                #endif

            case .date(let seconds):
                return Date(timeIntervalSinceReferenceDate: seconds)

            case .array(let array):
                let elements = array.map { object($0, keepsFirst: keepsFirst) }
                #if canImport(Darwin)
                    return elements as NSArray
                #else
                    return elements
                #endif

            case .dictionary(let members):
                var dictionary: [String: Any] = [:]
                for member in members where !keepsFirst || dictionary[member.key] == nil {
                    dictionary[member.key] = object(member.value, keepsFirst: keepsFirst)
                }
                return dictionary
            }
        }
    }

#endif
