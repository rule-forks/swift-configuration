// ===----------------------------------------------------------------------===//
//
// This source file is part of the SwiftConfiguration open source project
//
// Copyright (c) 2025 Apple Inc. and the SwiftConfiguration project authors
// Licensed under Apache License v2.0
//
// See LICENSE.txt for license information
// See CONTRIBUTORS.txt for the list of SwiftConfiguration project authors
//
// SPDX-License-Identifier: Apache-2.0
//
// Modified by rule.codes: the JSON is read by rule.codes' parser.
//
// ===----------------------------------------------------------------------===//

#if JSON

    import SystemPackage

    import Foundation

    @available(Configuration 1.0, *)
    public struct JSONSnapshot {

        public struct ParsingOptions: FileParsingOptions {
            public var bytesDecoder: any ConfigBytesFromStringDecoder

            public var secretsSpecifier: SecretsSpecifier<String, any Sendable>

            public init(
                bytesDecoder: some ConfigBytesFromStringDecoder = .base64,
                secretsSpecifier: SecretsSpecifier<String, any Sendable> = .none
            ) {
                self.bytesDecoder = bytesDecoder
                self.secretsSpecifier = secretsSpecifier
            }

            public static var `default`: Self {
                .init()
            }
        }

        static let keyEncoder: SeparatorKeyEncoder = .dotSeparated

        enum JSONNumberIsh: CustomStringConvertible {

            case bool(Bool)

            case int(Int)

            case double(Double)

            var description: String {
                switch self {
                case .bool(let bool):
                    return bool.description

                case .int(let int):
                    return int.description

                case .double(let double):
                    return double.description
                }
            }
        }

        enum JSONValue: CustomStringConvertible {

            case string(String)

            case number(JSONNumberIsh)

            case emptyArray

            case stringArray([String])

            case numberArray([JSONNumberIsh])

            var description: String {
                switch self {
                case .string(let string):
                    return "\(string)"

                case .number(let number):
                    return "\(number)"

                case .emptyArray:
                    return "[]"

                case .stringArray(let strings):
                    return strings.map(\.description).joined(separator: ",")

                case .numberArray(let numbers):
                    return numbers.map { "\($0)" }.joined(separator: ",")
                }
            }
        }

        internal struct ValueWrapper: CustomStringConvertible {

            var value: JSONValue

            var isSecret: Bool

            var description: String {
                if isSecret {
                    return "<REDACTED>"
                }
                return "\(value)"
            }
        }

        internal enum JSONConfigError: Swift.Error, CustomStringConvertible {

            case topLevelJSONValueIsNotObject

            case unsupportedPrimitiveValue([String], String)

            case unexpectedValueInArray([String], String)

            var description: String {
                switch self {
                case .topLevelJSONValueIsNotObject:
                    return "The top-level value of the JSON file must be an object."

                case .unsupportedPrimitiveValue(let keyPath, let typeName):
                    return "Unsupported primitive value type: \(typeName) at \(keyPath.joined(separator: "."))"

                case .unexpectedValueInArray(let keyPath, let typeName):
                    return "Unexpected value type: \(typeName) in array at \(keyPath.joined(separator: "."))"
                }
            }
        }

        var values: [String: ValueWrapper]

        public let providerName: String

        var bytesDecoder: any ConfigBytesFromStringDecoder

        private func parseValue(
            _ valueWrapper: ValueWrapper,
            key: AbsoluteConfigKey,
            type: ConfigType
        ) throws -> ConfigValue {
            func throwMismatch() throws -> Never {
                throw ConfigError.configValueNotConvertible(name: key.description, type: type)
            }
            func getIntIsh(_ number: JSONNumberIsh) throws -> Int {
                switch number {
                case .bool(let bool):
                    return bool ? 1 : 0

                case .int(let int):
                    return int

                case .double(let double):
                    guard let int = Int(exactly: double) else {
                        try throwMismatch()
                    }
                    return int
                }
            }
            func getDoubleIsh(_ number: JSONNumberIsh) throws -> Double {
                switch number {
                case .bool(let bool):
                    return bool ? 1 : 0

                case .int(let int):
                    guard let double = Double(exactly: int) else {
                        try throwMismatch()
                    }
                    return double

                case .double(let double):
                    return double
                }
            }
            func getBoolIsh(_ number: JSONNumberIsh) throws -> Bool {
                switch number {
                case .bool(let bool):
                    return bool

                case .int(let int):
                    return int != 0

                case .double(let double):
                    return double != 0
                }
            }
            let value = valueWrapper.value
            let content: ConfigContent
            switch type {
            case .string:
                guard case .string(let string) = value else {
                    try throwMismatch()
                }
                content = .string(string)

            case .int:
                guard case .number(let number) = value else {
                    try throwMismatch()
                }
                content = .int(try getIntIsh(number))

            case .double:
                guard case .number(let number) = value else {
                    try throwMismatch()
                }
                content = .double(try getDoubleIsh(number))

            case .bool:
                guard case .number(let number) = value else {
                    try throwMismatch()
                }
                content = .bool(try getBoolIsh(number))

            case .bytes:
                guard
                    case .string(let string) = value,
                    let bytesValue = bytesDecoder.decode(string)
                else {
                    try throwMismatch()
                }
                content = .bytes(bytesValue)

            case .stringArray:
                let innerValue: [String]
                switch value {
                case .emptyArray:
                    innerValue = []

                case .stringArray(let array):
                    innerValue = array

                default:
                    try throwMismatch()
                }
                content = .stringArray(innerValue)

            case .intArray:
                let innerValue: [Int]
                switch value {
                case .emptyArray:
                    innerValue = []

                case .numberArray(let array):
                    innerValue = try array.map(getIntIsh)

                default:
                    try throwMismatch()
                }
                content = .intArray(innerValue)

            case .doubleArray:
                let innerValue: [Double]
                switch value {
                case .emptyArray:
                    innerValue = []

                case .numberArray(let array):
                    innerValue = try array.map(getDoubleIsh)

                default:
                    try throwMismatch()
                }
                content = .doubleArray(innerValue)

            case .boolArray:
                let innerValue: [Bool]
                switch value {
                case .emptyArray:
                    innerValue = []

                case .numberArray(let array):
                    innerValue = try array.map(getBoolIsh)

                default:
                    try throwMismatch()
                }
                content = .boolArray(innerValue)

            case .byteChunkArray:
                let innerValue: [[UInt8]]
                switch value {
                case .emptyArray:
                    innerValue = []

                case .stringArray(let array):
                    innerValue = try array.map { stringValue in
                        guard let bytesValue = bytesDecoder.decode(stringValue) else {
                            try throwMismatch()
                        }
                        return bytesValue
                    }

                default:
                    try throwMismatch()
                }
                content = .byteChunkArray(innerValue)
            }
            return ConfigValue(content, isSecret: valueWrapper.isSecret)
        }
    }

    @available(Configuration 1.0, *)
    extension JSONSnapshot: FileConfigSnapshot {
        // swift-format-ignore: AllPublicDeclarationsHaveDocumentation
        public init(data: RawSpan, providerName: String, parsingOptions: ParsingOptions) throws {
            let text = data.withUnsafeBytes { [UInt8]($0) }
            guard let parsedDictionary = try JSONObject.parse(text) as? [String: any Sendable] else {
                throw JSONSnapshot.JSONConfigError.topLevelJSONValueIsNotObject
            }
            let values = try parseValues(
                parsedDictionary,
                keyEncoder: Self.keyEncoder,
                secretsSpecifier: parsingOptions.secretsSpecifier
            )
            self.init(
                values: values,
                providerName: providerName,
                bytesDecoder: parsingOptions.bytesDecoder
            )
        }
    }

    @available(Configuration 1.0, *)
    extension JSONSnapshot: ConfigSnapshot {
        // swift-format-ignore: AllPublicDeclarationsHaveDocumentation
        public func value(forKey key: AbsoluteConfigKey, type: ConfigType) throws -> LookupResult {
            let encodedKey = Self.keyEncoder.encode(key)
            return try withConfigValueLookup(encodedKey: encodedKey) {
                guard let value = values[encodedKey] else {
                    return nil
                }
                return try parseValue(value, key: key, type: type)
            }
        }
    }

    @available(Configuration 1.0, *)
    extension JSONSnapshot: CustomStringConvertible {
        // swift-format-ignore: AllPublicDeclarationsHaveDocumentation
        public var description: String {
            "\(providerName)[\(values.count) values]"
        }
    }

    @available(Configuration 1.0, *)
    extension JSONSnapshot: CustomDebugStringConvertible {
        // swift-format-ignore: AllPublicDeclarationsHaveDocumentation
        public var debugDescription: String {
            let prettyValues =
                values
                .sorted { $0.key < $1.key }
                .map { "\($0.key)=\($0.value)" }
                .joined(separator: ", ")
            return "\(providerName)[\(values.count) values: \(prettyValues)]"
        }
    }

    @available(Configuration 1.0, *)
    internal func parseValues(
        _ parsedDictionary: [String: any Sendable],
        keyEncoder: some ConfigKeyEncoder,
        secretsSpecifier: SecretsSpecifier<String, any Sendable>
    ) throws -> [String: JSONSnapshot.ValueWrapper] {
        var values: [String: JSONSnapshot.ValueWrapper] = [:]
        var valuesToIterate: [([String], any Sendable)] = parsedDictionary.map { ([$0], $1) }
        while !valuesToIterate.isEmpty {
            let (keyComponents, value) = valuesToIterate.removeFirst()
            if let dictionary = value as? [String: any Sendable] {
                valuesToIterate.append(contentsOf: dictionary.map { (keyComponents + [$0], $1) })
            } else {
                let primitiveValue: JSONSnapshot.JSONValue?
                if let array = value as? [any Sendable] {
                    if array.isEmpty {
                        primitiveValue = .emptyArray
                    } else {
                        let firstValue = array[0]
                        if firstValue is String {
                            primitiveValue = .stringArray(
                                try array.enumerated()
                                    .map { index, value in
                                        guard let string = value as? String else {
                                            throw JSONSnapshot.JSONConfigError.unexpectedValueInArray(
                                                keyComponents + ["\(index)"],
                                                "\(type(of: value))"
                                            )
                                        }
                                        return string
                                    }
                            )
                        } else if firstValue is Int || firstValue is Double || firstValue is Bool {
                            primitiveValue = .numberArray(
                                try array.enumerated()
                                    .map { index, value in
                                        if let int = value as? Int {
                                            return .int(int)
                                        } else if let double = value as? Double {
                                            return .double(double)
                                        } else if let bool = value as? Bool {
                                            return .bool(bool)
                                        } else {
                                            throw JSONSnapshot.JSONConfigError.unexpectedValueInArray(
                                                keyComponents + ["\(index)"],
                                                "\(type(of: value))"
                                            )
                                        }
                                    }
                            )
                        } else {
                            throw JSONSnapshot.JSONConfigError.unsupportedPrimitiveValue(
                                keyComponents + ["0"],
                                "\(type(of: firstValue))"
                            )
                        }
                    }
                } else {
                    if let string = value as? String {
                        primitiveValue = .string(string)
                    } else if let int = value as? Int {
                        primitiveValue = .number(.int(int))
                    } else if let double = value as? Double {
                        primitiveValue = .number(.double(double))
                    } else if let bool = value as? Bool {
                        primitiveValue = .number(.bool(bool))
                    } else if value is NSNull {
                        primitiveValue = nil
                    } else {
                        throw JSONSnapshot.JSONConfigError.unsupportedPrimitiveValue(
                            keyComponents,
                            "\(type(of: value))"
                        )
                    }
                }
                guard let primitiveValue else {
                    continue
                }
                let encodedKey = keyEncoder.encode(AbsoluteConfigKey(keyComponents))
                let isSecret = secretsSpecifier.isSecret(key: encodedKey, value: value)
                values[encodedKey] = .init(value: primitiveValue, isSecret: isSecret)
            }
        }
        return values
    }

#endif
