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
// Modified by rule.codes: Base64 is written by rule.codes' coder.
//
// ===----------------------------------------------------------------------===//

#if PropertyList

    import Foundation
    #if canImport(CoreFoundation)
        import CoreFoundation
    #endif

    @available(Configuration 1.0, *)
    public struct PropertyListSnapshot {

        public struct ParsingOptions: FileParsingOptions {
            public var secretsSpecifier: SecretsSpecifier<String, any Sendable>

            public init(
                secretsSpecifier: SecretsSpecifier<String, any Sendable> = .none
            ) {
                self.secretsSpecifier = secretsSpecifier
            }

            public static var `default`: Self {
                .init()
            }
        }

        static let keyEncoder: SeparatorKeyEncoder = .dotSeparated

        internal enum PlistNumberIsh: CustomStringConvertible {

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

        internal enum PlistValue: CustomStringConvertible {

            case string(String)

            case number(PlistNumberIsh)

            case data(Data)

            case emptyArray

            case stringArray([String])

            case numberArray([PlistNumberIsh])

            case dataArray([Data])

            var description: String {
                switch self {
                case .string(let string):
                    return string

                case .number(let number):
                    return "\(number)"

                case .data(let data):
                    return Base64.encode([UInt8](data))

                case .emptyArray:
                    return "[]"

                case .stringArray(let strings):
                    return strings.map(\.description).joined(separator: ",")

                case .numberArray(let numbers):
                    return numbers.map { "\($0)" }.joined(separator: ",")

                case .dataArray(let array):
                    return array.map { Base64.encode([UInt8]($0)) }.joined(separator: ",")
                }
            }
        }

        internal struct ValueWrapper: CustomStringConvertible {

            var value: PlistValue

            var isSecret: Bool

            var description: String {
                if isSecret {
                    return "<REDACTED>"
                }
                return "\(value)"
            }
        }

        internal enum PlistConfigError: Swift.Error, CustomStringConvertible {

            case topLevelPlistValueIsNotDictionary

            case unsupportedPrimitiveValue([String], String)

            case unexpectedValueInArray([String], String)

            var description: String {
                switch self {
                case .topLevelPlistValueIsNotDictionary:
                    return "The top-level value of the plist file must be a dictionary."

                case .unsupportedPrimitiveValue(let keyPath, let typeName):
                    return "Unsupported primitive value type: \(typeName) at \(keyPath.joined(separator: "."))"

                case .unexpectedValueInArray(let keyPath, let typeName):
                    return "Unexpected value type: \(typeName) in array at \(keyPath.joined(separator: "."))"
                }
            }
        }

        var values: [String: ValueWrapper]

        public let providerName: String

        private func parseValue(
            _ valueWrapper: ValueWrapper,
            key: AbsoluteConfigKey,
            type: ConfigType
        ) throws -> ConfigValue {
            func throwMismatch() throws -> Never {
                throw ConfigError.configValueNotConvertible(name: key.description, type: type)
            }
            func getIntIsh(_ number: PlistNumberIsh) throws -> Int {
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
            func getDoubleIsh(_ number: PlistNumberIsh) throws -> Double {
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
            func getBoolIsh(_ number: PlistNumberIsh) throws -> Bool {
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
                guard case .data(let data) = value else {
                    try throwMismatch()
                }
                content = .bytes([UInt8](data))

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

                case .dataArray(let array):
                    innerValue = array.map { [UInt8]($0) }

                default:
                    try throwMismatch()
                }
                content = .byteChunkArray(innerValue)
            }
            return ConfigValue(content, isSecret: valueWrapper.isSecret)
        }
    }

    @available(Configuration 1.0, *)
    extension PropertyListSnapshot: FileConfigSnapshot {
        // swift-format-ignore: AllPublicDeclarationsHaveDocumentation
        public init(data: RawSpan, providerName: String, parsingOptions: ParsingOptions) throws {
            let plistData = data.withUnsafeBytes { buffer in
                Data(buffer)
            }
            guard
                let parsedDictionary = try PropertyListSerialization.propertyList(
                    from: plistData,
                    format: nil
                ) as? [String: any Sendable]
            else {
                throw PlistConfigError.topLevelPlistValueIsNotDictionary
            }
            let values = try parsePlistValues(
                parsedDictionary,
                keyEncoder: Self.keyEncoder,
                secretsSpecifier: parsingOptions.secretsSpecifier
            )
            self.init(
                values: values,
                providerName: providerName
            )
        }
    }

    @available(Configuration 1.0, *)
    extension PropertyListSnapshot: ConfigSnapshot {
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
    extension PropertyListSnapshot: CustomStringConvertible {
        // swift-format-ignore: AllPublicDeclarationsHaveDocumentation
        public var description: String {
            "\(providerName)[\(values.count) values]"
        }
    }

    @available(Configuration 1.0, *)
    extension PropertyListSnapshot: CustomDebugStringConvertible {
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
    internal func parsePlistValues(
        _ parsedDictionary: [String: any Sendable],
        keyEncoder: some ConfigKeyEncoder,
        secretsSpecifier: SecretsSpecifier<String, any Sendable>
    ) throws -> [String: PropertyListSnapshot.ValueWrapper] {
        var values: [String: PropertyListSnapshot.ValueWrapper] = [:]
        var valuesToIterate: [([String], any Sendable)] = parsedDictionary.map { ([$0], $1) }
        while !valuesToIterate.isEmpty {
            let (keyComponents, value) = valuesToIterate.removeFirst()
            if let dictionary = value as? [String: any Sendable] {
                valuesToIterate.append(contentsOf: dictionary.map { (keyComponents + [$0], $1) })
            } else {
                let primitiveValue: PropertyListSnapshot.PlistValue?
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
                                            throw PropertyListSnapshot.PlistConfigError.unexpectedValueInArray(
                                                keyComponents + ["\(index)"],
                                                "\(type(of: value))"
                                            )
                                        }
                                        return string
                                    }
                            )
                        } else if parsePlistNumberIsh(firstValue) != nil {
                            primitiveValue = .numberArray(
                                try array.enumerated()
                                    .map { index, value in
                                        guard let number = parsePlistNumberIsh(value) else {
                                            throw PropertyListSnapshot.PlistConfigError.unexpectedValueInArray(
                                                keyComponents + ["\(index)"],
                                                "\(type(of: value))"
                                            )
                                        }
                                        return number
                                    }
                            )
                        } else if firstValue is Data {
                            primitiveValue = .dataArray(
                                try array.enumerated()
                                    .map { index, value in
                                        guard let data = value as? Data else {
                                            throw PropertyListSnapshot.PlistConfigError.unexpectedValueInArray(
                                                keyComponents + ["\(index)"],
                                                "\(type(of: value))"
                                            )
                                        }
                                        return data
                                    }
                            )
                        } else {
                            throw PropertyListSnapshot.PlistConfigError.unsupportedPrimitiveValue(
                                keyComponents + ["0"],
                                "\(type(of: firstValue))"
                            )
                        }
                    }
                } else {
                    if let string = value as? String {
                        primitiveValue = .string(string)
                    } else if let number = parsePlistNumberIsh(value) {
                        primitiveValue = .number(number)
                    } else if let data = value as? Data {
                        primitiveValue = .data(data)
                    } else {
                        throw PropertyListSnapshot.PlistConfigError.unsupportedPrimitiveValue(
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

    @available(Configuration 1.0, *)
    private func parsePlistNumberIsh(_ value: any Sendable) -> PropertyListSnapshot.PlistNumberIsh? {
        #if canImport(CoreFoundation)
            if let number = value as? NSNumber {
                if number === kCFBooleanTrue {
                    return .bool(true)
                } else if number === kCFBooleanFalse {
                    return .bool(false)
                }

                #if canImport(ObjectiveC)
                    let nsNumber = number as CFNumber
                #else
                    let nsNumber = unsafeBitCast(number, to: CFNumber.self)
                #endif
                let type = CFNumberGetType(nsNumber)
                switch type {
                case .sInt8Type, .charType, .sInt16Type, .shortType, .sInt32Type, .intType, .sInt64Type, .longLongType,
                    .nsIntegerType, .longType, .cfIndexType:
                    return .int(number.intValue)

                case .float32Type, .floatType, .float64Type, .doubleType, .cgFloatType:
                    return .double(number.doubleValue)

                default:
                    return nil
                }
            }
        #endif

        if let bool = value as? Bool {
            return .bool(bool)
        } else if let int = value as? Int {
            return .int(int)
        } else if let double = value as? Double {
            return .double(double)
        }
        return nil
    }

#endif
